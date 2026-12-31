namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>The Budget Reached playbook event and its settings (#218).</summary>
codeunit 10035456 "LLM Budget Reached Event ori" implements "Bifrost Event ori", "Bifrost Event Setup ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        LimitTypeTok: Label 'limitType', Locked = true;
        LimitTok: Label 'limit', Locked = true;

    /// <summary>The main record is the language model.</summary>
    procedure GetMainTableId(SetupCode: Code[20]): Integer
    begin
        exit(Database::"Bifrost Language Model ori");
    end;

    /// <summary>Usage is saved inside the caller's transaction.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(false);
    end;

    /// <summary>Appends the value definitions.</summary>
    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    var
        ModelLbl: Label 'Language model code', Comment = 'is-IS=Kóti mállíkans';
        PeriodLbl: Label 'Calendar month (yyyy-MM)', Comment = 'is-IS=Almanaksmánuður (yyyy-MM)';
        AmountBeforeLbl: Label 'Estimated cost of the month before this usage', Comment = 'is-IS=Áætlaður kostnaður mánaðarins á undan þessari notkun';
        AmountLbl: Label 'Estimated cost of the month after this usage', Comment = 'is-IS=Áætlaður kostnaður mánaðarins eftir þessa notkun';
        CurrencyLbl: Label 'Usage currency of the cost', Comment = 'is-IS=Notkunargjaldmiðill kostnaðarins';
        TokensBeforeLbl: Label 'Tokens of the month before this usage', Comment = 'is-IS=Tákn mánaðarins fyrir þessa notkun';
        TokensLbl: Label 'Tokens of the month after this usage', Comment = 'is-IS=Tákn mánaðarins eftir þessa notkun';
    begin
        AddDefinition(Definitions, 'model', 'text', ModelLbl);
        AddDefinition(Definitions, 'period', 'text', PeriodLbl);
        AddDefinition(Definitions, 'amountBefore', 'decimal', AmountBeforeLbl);
        AddDefinition(Definitions, 'amount', 'decimal', AmountLbl);
        AddDefinition(Definitions, 'currencyCode', 'text', CurrencyLbl);
        AddDefinition(Definitions, 'tokensBefore', 'integer', TokensBeforeLbl);
        AddDefinition(Definitions, 'tokens', 'integer', TokensLbl);
    end;

    /// <summary>Adds the event values to the request without replacing what the caller put there.</summary>
    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        Name: Text;
        Token: JsonToken;
    begin
        foreach Name in Values.Keys() do
            if not Data.Contains(Name) then begin
                Values.Get(Name, Token);
                Data.Add(Name, Token.Clone());
            end;
    end;

    /// <summary>The newest usage of this month with a model and tokens. Writes nothing.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Bifrost Language Model ori", 'R', InherentPermissionsScope::Both)]
    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        UsageLog: Record "LLM Usage Log ori";
        LanguageModel: Record "Bifrost Language Model ori";
        Monitor: Codeunit "LLM Budget Monitor ori";
        Tokens: BigInteger;
        OwnTokens: BigInteger;
        Cost: Decimal;
    begin
        if not UsageLog.ReadPermission() then
            exit(false);
        UsageLog.SetRange("Call Date", CalcDate('<-CM>', Today()), CalcDate('<CM>', Today()));
        UsageLog.SetFilter("Language Model Code", '<>%1', '');
        UsageLog.Ascending(false);
        if UsageLog.FindSet() then
            repeat
                OwnTokens := UsageLog."Input Tokens" + UsageLog."Output Tokens";
                if OwnTokens > 0 then
                    if LanguageModel.Get(UsageLog."Language Model Code") then begin
                        Monitor.TotalsUpTo(UsageLog."Language Model Code", UsageLog."Currency Code", UsageLog."Call Date", UsageLog."Entry No.", Tokens, Cost);
                        MainRecord.GetTable(LanguageModel);
                        Values := Monitor.BuildValues(UsageLog."Language Model Code", UsageLog."Call Date", UsageLog."Currency Code", Cost - UsageLog.Cost, Cost, Tokens - OwnTokens, Tokens);
                        exit(true);
                    end;
            until UsageLog.Next() = 0;
        exit(false);
    end;

    /// <summary>The event has its own setup page.</summary>
    procedure HasSetupPage(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    /// <summary>Opens the limit of one event line.</summary>
    procedure OpenSetup(SetupCode: Code[20])
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        Setting.FilterGroup(2);
        Setting.SetRange("Setup Code", SetupCode);
        Setting.FilterGroup(0);
        Page.RunModal(Page::"LLM Budget Setup ori", Setting);
    end;

    /// <summary>The limit in words or which value is missing, and whether usage recording is off.</summary>
    procedure GetSummary(SetupCode: Code[20]): Text
    var
        Setting: Record "LLM Budget Setting ori";
        UsageSetup: Record "LLM Usage Setup ori";
        Summary: Text;
        CostLbl: Label 'Estimated cost of a language model reaches %1 in a month.', Comment = '%1 = limit, is-IS=Áætlaður kostnaður mállíkans nær %1 í mánuði.';
        TokensLbl: Label 'Tokens of a language model reach %1 in a month.', Comment = '%1 = limit, is-IS=Tákn mállíkans ná %1 í mánuði.';
        OffLbl: Label 'Usage recording is off: not reported.', Comment = 'is-IS=Slökkt á notkunarskráningu: ekki tilkynnt.';
        SummaryLbl: Label '%1 %2', Locked = true;
    begin
        // A line without a stored setting has neither value.
        if not Setting.Get(SetupCode) then
            Setting.Init();
        Summary := Setting.MissingText();
        if Summary = '' then
            if Setting."Limit Type" = Setting."Limit Type"::Cost then
                Summary := StrSubstNo(CostLbl, Setting."Limit")
            else
                Summary := StrSubstNo(TokensLbl, Setting."Limit");
        if not UsageSetup.IsRecordingEnabled() then
            Summary := StrSubstNo(SummaryLbl, Summary, OffLbl);
        exit(Summary);
    end;

    /// <summary>Narrows the match to the lines whose limit this occurrence passes.</summary>
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        if not IsMatch then
            exit;
        if not Setting.Get(SetupCode) then begin
            IsMatch := false;
            exit;
        end;
        IsMatch := Setting.IsPassed(Values.GetDecimal('amountBefore'), Values.GetDecimal('amount'), Values.GetBigInteger('tokensBefore'), Values.GetBigInteger('tokens'));
    end;

    /// <summary>Adds limitType and limit when the line has them.</summary>
    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        if not Setting.Get(SetupCode) then
            exit;
        if Setting."Limit Type" <> Setting."Limit Type"::" " then
            Settings.Add(LimitTypeTok, Setting."Limit Type".Names().Get(Setting."Limit Type".Ordinals().IndexOf(Setting."Limit Type".AsInteger())));
        if Setting."Limit" > 0 then
            Settings.Add(LimitTok, Setting."Limit");
    end;

    /// <summary>Writes the limit. A name left out keeps its value; the result must be complete or nothing is saved.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    var
        Setting: Record "LLM Budget Setting ori";
        Exists: Boolean;
        Name: Text;
        Token: JsonToken;
        NewType: Enum "LLM Budget Limit Type ori";
        NewLimit: Decimal;
        UnknownErr: Label 'Unknown setting %1. Use limitType and limit.', Comment = '%1 = JSON name, is-IS=Óþekkt stilling %1. Notið limitType og limit.';
        TypeErr: Label 'limitType must be the text Cost or Tokens.', Comment = 'is-IS=limitType verður að vera textinn Cost eða Tokens.';
        NumberErr: Label 'limit must be a number above zero.', Comment = 'is-IS=limit verður að vera tala hærri en núll.';
        IncompleteErr: Label 'Give both limitType and limit; nothing was saved.', Comment = 'is-IS=Gefið bæði limitType og limit; ekkert var vistað.';
    begin
        Exists := Setting.Get(SetupCode);
        if not Exists then
            Setting."Setup Code" := SetupCode;
        NewType := Setting."Limit Type";
        NewLimit := Setting."Limit";
        foreach Name in Settings.Keys() do begin
            Settings.Get(Name, Token);
            case Name of
                LimitTypeTok:
                    begin
                        if not Token.IsValue() then
                            Error(TypeErr);
                        case Format(Token) of
                            '"Cost"':
                                NewType := NewType::Cost;
                            '"Tokens"':
                                NewType := NewType::Tokens;
                            else
                                Error(TypeErr);
                        end;
                    end;
                LimitTok:
                    begin
                        if not Token.IsValue() then
                            Error(NumberErr);
                        // A JSON string is formatted with quotes and is refused.
                        if not Evaluate(NewLimit, Format(Token), 9) then
                            Error(NumberErr);
                        if NewLimit <= 0 then
                            Error(NumberErr);
                    end;
                else
                    Error(UnknownErr, Name);
            end;
        end;
        if (NewType = NewType::" ") or (NewLimit <= 0) then
            Error(IncompleteErr);
        Setting."Limit Type" := NewType;
        Setting.Validate("Limit", NewLimit);
        if Exists then
            Setting.Modify(true)
        else
            Setting.Insert(true);
    end;

    /// <summary>Deletes the limit of one event line, if it has one.</summary>
    procedure DeleteSettings(SetupCode: Code[20])
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        if Setting.Get(SetupCode) then
            Setting.Delete(true);
    end;

    local procedure AddDefinition(var Definitions: JsonArray; Name: Text; Type: Text; Description: Text)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', Name);
        Definition.Add('type', Type);
        Definition.Add('description', Description);
        Definitions.Add(Definition);
    end;
}
