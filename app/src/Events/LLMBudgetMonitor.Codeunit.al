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

    /// <summary>Reports the saved rows that pass a limit. The buffer is emptied.</summary>
    /// <remarks>
    /// Rows with no other save's rows between them are one run: one occurrence per currency, with the total before the
    /// first and after the last row. The run's token change is on the first currency only, so a token limit matches once.
    /// Another save's rows start a new run, so no two occurrences cover the same part of the month's total.
    /// </remarks>
    procedure ReportSaved(var TempSaved: Record "LLM Usage Log ori" temporary)
    var
        Setting: Record "LLM Budget Setting ori";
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
            TempSaved.SetRange("Language Model Code", TempSaved."Language Model Code");
            TempSaved.SetRange("Call Date", CalcDate('<-CM>', TempSaved."Call Date"), CalcDate('<CM>', TempSaved."Call Date"));
            ReportModelMonth(TempSaved);
            TempSaved.DeleteAll();
            TempSaved.Reset();
        end;
    end;

    /// <summary>The saved rows of one model and month, in entry number order.</summary>
    local procedure ReportModelMonth(var TempSaved: Record "LLM Usage Log ori" temporary)
    var
        CostBefore: Dictionary of [Code[10], Decimal];
        CostAfter: Dictionary of [Code[10], Decimal];
        ModelCode: Code[20];
        CallDate: Date;
        TokensBefore: BigInteger;
        Tokens: BigInteger;
        RowTokensBefore: BigInteger;
        RowTokens: BigInteger;
        RowCost: Decimal;
    begin
        if not TempSaved.FindSet() then
            exit;
        ModelCode := TempSaved."Language Model Code";
        CallDate := TempSaved."Call Date";
        TokensBefore := 0;
        Tokens := 0;
        repeat
            TotalsUpTo(ModelCode, TempSaved."Currency Code", TempSaved."Call Date", TempSaved."Entry No.", RowTokens, RowCost);
            RowTokensBefore := RowTokens - TempSaved."Input Tokens" - TempSaved."Output Tokens";
            if (CostAfter.Count() > 0) and (RowTokensBefore <> Tokens) then begin
                ReportRun(ModelCode, CallDate, CostBefore, CostAfter, TokensBefore, Tokens);
                Clear(CostBefore);
                Clear(CostAfter);
            end;
            if CostAfter.Count() = 0 then
                TokensBefore := RowTokensBefore;
            Tokens := RowTokens;
            if not CostBefore.ContainsKey(TempSaved."Currency Code") then
                CostBefore.Add(TempSaved."Currency Code", RowCost - TempSaved.Cost);
            CostAfter.Set(TempSaved."Currency Code", RowCost);
        until TempSaved.Next() = 0;
        ReportRun(ModelCode, CallDate, CostBefore, CostAfter, TokensBefore, Tokens);
    end;

    /// <summary>One occurrence per currency of a run, in the order the currencies were first saved.</summary>
    local procedure ReportRun(ModelCode: Code[20]; CallDate: Date; CostBefore: Dictionary of [Code[10], Decimal]; CostAfter: Dictionary of [Code[10], Decimal]; TokensBefore: BigInteger; Tokens: BigInteger)
    var
        CurrencyCode: Code[10];
    begin
        foreach CurrencyCode in CostAfter.Keys() do begin
            Report(ModelCode, CallDate, CurrencyCode, CostBefore.Get(CurrencyCode), CostAfter.Get(CurrencyCode), TokensBefore, Tokens);
            TokensBefore := Tokens;
        end;
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Bifrost Language Model ori", 'R', InherentPermissionsScope::Both)]
    local procedure Report(ModelCode: Code[20]; CallDate: Date; CurrencyCode: Code[10]; CostBefore: Decimal; Cost: Decimal; TokensBefore: BigInteger; Tokens: BigInteger)
    var
        LanguageModel: Record "Bifrost Language Model ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
    begin
        if not AnyLimitPassed(CostBefore, Cost, TokensBefore, Tokens) then
            exit;
        if not LanguageModel.Get(ModelCode) then
            exit;
        MainRecord.GetTable(LanguageModel);
        Events.Raise(EventType::"Budget Reached", MainRecord, BuildValues(ModelCode, CallDate, CurrencyCode, CostBefore, Cost, TokensBefore, Tokens));
        MainRecord.Close();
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
