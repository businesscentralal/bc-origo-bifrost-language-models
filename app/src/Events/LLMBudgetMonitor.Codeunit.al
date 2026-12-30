namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>Reports the Budget Reached event when a save of usage rows passes a stored limit (#218).</summary>
/// <remarks>
/// Takes no lock: a provider call may follow in the caller's transaction. The total after a save is every entry of the
/// month up to the last saved entry number, uncommitted ones included, so two saves at once see each other in one order.
/// </remarks>
codeunit 10035457 "LLM Budget Monitor ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    /// <summary>Raises the event once per model, month and currency of the saved rows. The buffer is emptied.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Bifrost Language Model ori", 'R', InherentPermissionsScope::Both)]
    procedure ReportSaved(var TempSaved: Record "LLM Usage Log ori" temporary)
    var
        Setting: Record "LLM Budget Setting ori";
        LanguageModel: Record "Bifrost Language Model ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
        ModelCode: Code[20];
        CurrencyCode: Code[10];
        CallDate: Date;
        LastEntryNo: BigInteger;
        AddedTokens: BigInteger;
        AddedCost: Decimal;
        Tokens: BigInteger;
        Cost: Decimal;
    begin
        // Without a stored limit nothing is totalled and nothing is reported.
        if Setting.IsEmpty() then
            exit;
        TempSaved.Reset();
        if TempSaved.FindSet() then
            repeat
                if (TempSaved."Language Model Code" = '') or (TempSaved."Input Tokens" + TempSaved."Output Tokens" = 0) then
                    TempSaved.Delete();
            until TempSaved.Next() = 0;
        while TempSaved.FindFirst() do begin
            ModelCode := TempSaved."Language Model Code";
            CurrencyCode := TempSaved."Currency Code";
            CallDate := TempSaved."Call Date";
            TempSaved.SetRange("Language Model Code", ModelCode);
            TempSaved.SetRange("Currency Code", CurrencyCode);
            TempSaved.SetRange("Call Date", CalcDate('<-CM>', CallDate), CalcDate('<CM>', CallDate));
            TempSaved.CalcSums("Input Tokens", "Output Tokens", Cost);
            AddedTokens := TempSaved."Input Tokens" + TempSaved."Output Tokens";
            AddedCost := TempSaved.Cost;
            TempSaved.FindLast();
            LastEntryNo := TempSaved."Entry No.";
            TempSaved.DeleteAll();
            TempSaved.Reset();

            TotalsUpTo(ModelCode, CurrencyCode, CallDate, LastEntryNo, Tokens, Cost);
            if AnyLimitPassed(Cost - AddedCost, Cost, Tokens - AddedTokens, Tokens) then
                if LanguageModel.Get(ModelCode) then begin
                    MainRecord.GetTable(LanguageModel);
                    Events.Raise(EventType::"Budget Reached", MainRecord, BuildValues(ModelCode, CallDate, CurrencyCode, Cost - AddedCost, Cost, Tokens - AddedTokens, Tokens));
                    MainRecord.Close();
                end;
        end;
    end;

    /// <summary>The Values of one occurrence.</summary>
    procedure BuildValues(ModelCode: Code[20]; CallDate: Date; CurrencyCode: Code[10]; CostBefore: Decimal; Cost: Decimal; TokensBefore: BigInteger; Tokens: BigInteger) Values: JsonObject
    var
        PeriodTok: Label '<Year4>-<Month,2>', Locked = true;
    begin
        Values.Add('model', ModelCode);
        Values.Add('period', Format(CallDate, 0, PeriodTok));
        Values.Add('amountBefore', CostBefore);
        Values.Add('amount', Cost);
        Values.Add('currencyCode', CurrencyCode);
        Values.Add('tokensBefore', TokensBefore);
        Values.Add('tokens', Tokens);
    end;

    /// <summary>
    /// The month's totals of a model up to an entry number: tokens (input and output) across all currencies, cost in one
    /// currency. Detail rows and daily totals, so compression changes nothing.
    /// </summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"LLM Usage Log ori", 'R', InherentPermissionsScope::Both)]
    [InherentPermissions(PermissionObjectType::TableData, Database::"LLM Usage Daily ori", 'R', InherentPermissionsScope::Both)]
    procedure TotalsUpTo(ModelCode: Code[20]; CurrencyCode: Code[10]; CallDate: Date; LastEntryNo: BigInteger; var Tokens: BigInteger; var Cost: Decimal)
    var
        FirstDay: Date;
        LastDay: Date;
        RecentFrom: Date;
        DetailTokens: BigInteger;
        DetailCost: Decimal;
        DailyTokens: BigInteger;
        DailyCost: Decimal;
        CheckTokens: BigInteger;
        CheckCost: Decimal;
        Attempt: Integer;
    begin
        Tokens := 0;
        Cost := 0;
        FirstDay := CalcDate('<-CM>', CallDate);
        LastDay := CalcDate('<CM>', CallDate);
        // Compression only moves days before yesterday. Those are read committed; the detail is read again after the daily
        // totals, so a compression that finishes in between is not counted twice or missed.
        RecentFrom := Today() - 1;
        if FirstDay < RecentFrom then begin
            repeat
                Attempt += 1;
                DetailTotals(ModelCode, CurrencyCode, FirstDay, MinDate(LastDay, RecentFrom - 1), LastEntryNo, IsolationLevel::ReadCommitted, DetailTokens, DetailCost);
                DailyTotals(ModelCode, CurrencyCode, FirstDay, LastDay, DailyTokens, DailyCost);
                DetailTotals(ModelCode, CurrencyCode, FirstDay, MinDate(LastDay, RecentFrom - 1), LastEntryNo, IsolationLevel::ReadCommitted, CheckTokens, CheckCost);
            until ((DetailTokens = CheckTokens) and (DetailCost = CheckCost)) or (Attempt = 3);
            Tokens := CheckTokens + DailyTokens;
            Cost := CheckCost + DailyCost;
        end else begin
            DailyTotals(ModelCode, CurrencyCode, FirstDay, LastDay, Tokens, Cost);
            RecentFrom := FirstDay;
        end;
        if LastDay >= RecentFrom then begin
            DetailTotals(ModelCode, CurrencyCode, RecentFrom, LastDay, LastEntryNo, IsolationLevel::ReadUncommitted, DetailTokens, DetailCost);
            Tokens += DetailTokens;
            Cost += DetailCost;
        end;
    end;

    local procedure DetailTotals(ModelCode: Code[20]; CurrencyCode: Code[10]; FromDate: Date; ToDate: Date; LastEntryNo: BigInteger; Isolation: IsolationLevel; var Tokens: BigInteger; var Cost: Decimal)
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        UsageLog.ReadIsolation := Isolation;
        UsageLog.SetRange("Language Model Code", ModelCode);
        UsageLog.SetRange("Call Date", FromDate, ToDate);
        UsageLog.SetFilter("Entry No.", '..%1', LastEntryNo);
        UsageLog.CalcSums("Input Tokens", "Output Tokens");
        Tokens := UsageLog."Input Tokens" + UsageLog."Output Tokens";
        UsageLog.SetRange("Currency Code", CurrencyCode);
        UsageLog.CalcSums(Cost);
        Cost := UsageLog.Cost;
    end;

    local procedure DailyTotals(ModelCode: Code[20]; CurrencyCode: Code[10]; FromDate: Date; ToDate: Date; var Tokens: BigInteger; var Cost: Decimal)
    var
        Daily: Record "LLM Usage Daily ori";
    begin
        Daily.ReadIsolation := IsolationLevel::ReadCommitted;
        Daily.SetRange("Language Model Code", ModelCode);
        Daily.SetRange("Call Date", FromDate, ToDate);
        Daily.CalcSums("Input Tokens", "Output Tokens");
        Tokens := Daily."Input Tokens" + Daily."Output Tokens";
        Daily.SetRange("Currency Code", CurrencyCode);
        Daily.CalcSums(Cost);
        Cost := Daily.Cost;
    end;

    local procedure MinDate(First: Date; Second: Date): Date
    begin
        if First < Second then
            exit(First);
        exit(Second);
    end;

    local procedure AnyLimitPassed(CostBefore: Decimal; Cost: Decimal; TokensBefore: BigInteger; Tokens: BigInteger): Boolean
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        if Setting.FindSet() then
            repeat
                if Setting.IsPassed(CostBefore, Cost, TokensBefore, Tokens) then
                    exit(true);
            until Setting.Next() = 0;
        exit(false);
    end;
}
