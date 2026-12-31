namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>Issue 218: the Budget Reached playbook event.</summary>
codeunit 96187 "LLM 218 Budget Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Listener: Codeunit "LLM 218 Listener";
        Mock: Codeunit "LLM 168 Usage Mock";
        ModelTok: Label 'LLM218-A', Locked = true;
        OtherTok: Label 'LLM218-B', Locked = true;
        LineTok: Label 'LLM218-L1', Locked = true;
        Line2Tok: Label 'LLM218-L2', Locked = true;
        OtherLineTok: Label 'LLM218-L3', Locked = true;

    [Test]
    procedure AC01_EventInEnum_DefinitionsMainRecordAndFilter()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
        BudgetEvent: Interface "Bifrost Event ori";
        Setup: Interface "Bifrost Event Setup ori";
        Definitions: JsonArray;
        Token: JsonToken;
        Names: Text;
    begin
        Initialize();
        Assert.IsTrue(EventType.Ordinals().Contains(EventType::"Budget Reached".AsInteger()), 'The event is in the enum.');
        BudgetEvent := EventType::"Budget Reached";
        Setup := EventType::"Budget Reached";
        Assert.AreEqual(Database::"Bifrost Language Model ori", BudgetEvent.GetMainTableId(''), 'Main record.');
        Assert.IsFalse(BudgetEvent.IsSyncAllowed(LineTok), 'Usage is saved inside the caller''s transaction.');
        Assert.IsTrue(Setup.HasSetupPage(LineTok), 'Own setup page.');
        BudgetEvent.GetValueDefinitions('', Definitions);
        foreach Token in Definitions do
            Names += Token.AsObject().GetText('name') + ':' + Token.AsObject().GetText('type') + ';';
        Assert.AreEqual('model:text;period:text;amountBefore:decimal;amount:decimal;currencyCode:text;tokensBefore:integer;tokens:integer;', Names, 'Value definitions.');
        // Example filter: one model code.
        MainRecord.Open(BudgetEvent.GetMainTableId(''));
        MainRecord.SetView('WHERE(Code=FILTER(' + ModelTok + '))');
        Assert.AreEqual(1, MainRecord.Count(), 'The example filter picks one model.');
        LanguageModel.Get(ModelTok);
    end;

    [Test]
    procedure AC01_WithoutListener_UsageSavedAsBefore()
    var
        Events: Codeunit "Bifrost Events ori";
        EventType: Enum "Bifrost Event Type ori";
        Values: JsonObject;
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Save(ModelTok, 20);
        Assert.AreEqual(1, Entries(ModelTok), 'The entry is saved.');
        Assert.IsFalse(Events.Raise(EventType::"Budget Reached", Values), 'Nothing handles the event without a listener.');
    end;

    [Test]
    procedure AC02_CostLimit_ExactlyToLimit_OncePerMonth()
    var
        Values: JsonObject;
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        // The previous month is over the limit: this month still starts from zero.
        SeedEntry(ModelTok, PreviousMonthDate(), 500, 500, 'ISK');
        BindSubscription(Listener);
        Save(ModelTok, 99);
        Assert.AreEqual(0, Listener.Count(), 'Below the limit: nothing.');
        Save(ModelTok, 1);
        Save(ModelTok, 50);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'Once, when the limit is reached; not on later calls.');
        Assert.AreEqual(1, Listener.LineMatches(LineTok), 'The line matches once.');
        Assert.AreEqual(ModelTok, Listener.MainModel(1), 'The main record is the model.');
        Values := Listener.ValuesOf(1);
        Assert.AreEqual(ModelTok, Values.GetText('model'), 'model');
        Assert.AreEqual(CopyStr(Format(Today(), 0, 9), 1, 7), Values.GetText('period'), 'period');
        Assert.AreEqual(99, Values.GetDecimal('amountBefore'), 'amountBefore');
        Assert.AreEqual(100, Values.GetDecimal('amount'), 'amount');
        Assert.AreEqual('ISK', Values.GetText('currencyCode'), 'currencyCode');
        Assert.AreEqual(99, Values.GetInteger('tokensBefore'), 'tokensBefore');
        Assert.AreEqual(100, Values.GetInteger('tokens'), 'tokens');
        Assert.AreEqual(7, Values.Keys().Count(), 'Identity, numbers and currency only.');
    end;

    [Test]
    procedure AC02_CostLimit_FarOver_Once()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        BindSubscription(Listener);
        Save(ModelTok, 1000);
        Save(ModelTok, 1000);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'Once.');
        Assert.AreEqual(0, Listener.ValuesOf(1).GetDecimal('amountBefore'), 'Jumped from zero.');
        Assert.AreEqual(1000, Listener.ValuesOf(1).GetDecimal('amount'), 'Far over.');
    end;

    [Test]
    procedure AC02_TokenLimit_ExactAndFarOver()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 100);
        Listener.AddLine(LineTok, ModelTok + '|' + OtherTok);
        SeedEntry(ModelTok, PreviousMonthDate(), 500, 500, 'ISK');
        BindSubscription(Listener);
        Save(ModelTok, 99);
        Assert.AreEqual(0, Listener.Count(), 'Below the limit.');
        Save(ModelTok, 1);
        Save(ModelTok, 1);
        Save(OtherTok, 5000);
        Save(OtherTok, 5000);
        UnbindSubscription(Listener);
        Assert.AreEqual(2, Listener.Count(), 'Each model once.');
        Assert.AreEqual(2, Listener.LineMatches(LineTok), 'The limit applies to each model by itself.');
        Assert.AreEqual(100, Listener.ValuesOf(1).GetInteger('tokens'), 'Exactly to the limit.');
        Assert.AreEqual(5000, Listener.ValuesOf(2).GetInteger('tokens'), 'Far over.');
    end;

    [Test]
    procedure AC03_TwoLimits_EachOnce_OtherModelNot()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 80);
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Cost, 100);
        AddSetting(OtherLineTok, "LLM Budget Limit Type ori"::Cost, 80);
        Listener.AddLine(LineTok, ModelTok);
        Listener.AddLine(Line2Tok, ModelTok);
        Listener.AddLine(OtherLineTok, OtherTok);
        BindSubscription(Listener);
        Save(ModelTok, 85);
        Save(ModelTok, 20);
        Save(ModelTok, 20);
        UnbindSubscription(Listener);
        Assert.AreEqual(2, Listener.Count(), 'Two limits passed by two calls.');
        Assert.AreEqual(1, Listener.LineMatches(LineTok), '80 once.');
        Assert.AreEqual(1, Listener.LineMatches(Line2Tok), '100 once.');
        Assert.AreEqual(0, Listener.LineMatches(OtherLineTok), 'A line for another model does not match.');
    end;

    [Test]
    procedure AC03_OneSavePassesBothLimits_OneEventBothLines()
    var
        Usage: Codeunit "LLM Usage Recorder ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 80);
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        Listener.AddLine(Line2Tok, ModelTok);
        Save(ModelTok, 10);
        BindSubscription(Listener);
        // Several calls saved together are reported once: before the first and after the last.
        Usage.BeginScope();
        Save(ModelTok, 60);
        Save(ModelTok, 60);
        Usage.EndScope();
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'One event.');
        Assert.AreEqual(10, Listener.ValuesOf(1).GetDecimal('amountBefore'), 'Before the first call.');
        Assert.AreEqual(130, Listener.ValuesOf(1).GetDecimal('amount'), 'After the last call.');
        Assert.AreEqual(1, Listener.LineMatches(LineTok), '80 matches.');
        Assert.AreEqual(1, Listener.LineMatches(Line2Tok), '100 matches.');
    end;

    [Test]
    procedure AC02_CostPerCurrency_TokensAcrossCurrencies()
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 100);
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Tokens, 100);
        Listener.AddLine(LineTok, ModelTok);
        Listener.AddLine(Line2Tok, ModelTok);
        SeedEntry(ModelTok, Today(), 90, 90, 'USD');
        BindSubscription(Listener);
        Save(ModelTok, 20);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'The token limit is passed.');
        Assert.AreEqual(0, Listener.LineMatches(LineTok), 'Currencies are never added together.');
        Assert.AreEqual(1, Listener.LineMatches(Line2Tok), 'Tokens count across currencies.');
        Assert.AreEqual(20, Listener.ValuesOf(1).GetDecimal('amount'), 'Only the currency of the entry.');
        Assert.AreEqual(110, Listener.ValuesOf(1).GetInteger('tokens'), 'All tokens.');
        LanguageModel.Get(ModelTok);
    end;

    [Test]
    procedure AC02_OneSaveMixedCurrencies_TokenLimitOnce()
    var
        TempSaved: Record "LLM Usage Log ori" temporary;
        Monitor: Codeunit "LLM Budget Monitor ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 100);
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        Listener.AddLine(Line2Tok, ModelTok);
        SeedSaved(TempSaved, 60, 'USD');
        SeedSaved(TempSaved, 60, 'ISK');
        SeedSaved(TempSaved, 60, 'USD');
        BindSubscription(Listener);
        Monitor.ReportSaved(TempSaved);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.LineMatches(LineTok), 'The token limit is passed once.');
        Assert.AreEqual(1, Listener.LineMatches(Line2Tok), 'The USD cost limit is passed once.');
    end;

    [Test]
    procedure AC02_OneSaveTwoCurrencies_OneOccurrencePerCurrency()
    var
        TempSaved: Record "LLM Usage Log ori" temporary;
        Monitor: Codeunit "LLM Budget Monitor ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 80);
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        Listener.AddLine(Line2Tok, ModelTok);
        SeedSaved(TempSaved, 90, 'USD');
        SeedSaved(TempSaved, 1, 'ISK');
        SeedSaved(TempSaved, 20, 'USD');
        BindSubscription(Listener);
        Monitor.ReportSaved(TempSaved);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'One occurrence for USD; ISK passes nothing.');
        Assert.AreEqual(1, Listener.LineMatches(LineTok), 'The first limit matches.');
        Assert.AreEqual(1, Listener.LineMatches(Line2Tok), 'The second limit matches.');
        Assert.AreEqual('USD', Listener.ValuesOf(1).GetText('currencyCode'), 'Currency.');
        Assert.AreEqual(0, Listener.ValuesOf(1).GetDecimal('amountBefore'), 'Before the first row.');
        Assert.AreEqual(110, Listener.ValuesOf(1).GetDecimal('amount'), 'After the last row.');
        Assert.AreEqual(0, Listener.ValuesOf(1).GetInteger('tokensBefore'), 'Tokens before the save.');
        Assert.AreEqual(111, Listener.ValuesOf(1).GetInteger('tokens'), 'Tokens after the save.');
    end;

    [Test]
    procedure AC02_InterleavedSaves_TokenLimitOnce()
    var
        TempFirst: Record "LLM Usage Log ori" temporary;
        TempSecond: Record "LLM Usage Log ori" temporary;
        Monitor: Codeunit "LLM Budget Monitor ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 100);
        Listener.AddLine(LineTok, ModelTok);
        // Two sessions whose rows alternate.
        SeedSaved(TempFirst, 30, 'ISK');
        SeedSaved(TempSecond, 30, 'ISK');
        SeedSaved(TempFirst, 30, 'ISK');
        SeedSaved(TempSecond, 30, 'ISK');
        BindSubscription(Listener);
        Monitor.ReportSaved(TempFirst);
        Monitor.ReportSaved(TempSecond);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.LineMatches(LineTok), 'Only the save with the passing row matches.');
    end;

    [Test]
    procedure AC04_Compression_NoEvent_TotalUnchanged()
    var
        UsageLog: Record "LLM Usage Log ori";
        Daily: Record "LLM Usage Daily ori";
        Compression: Codeunit "LLM Usage Compression ori";
        Monitor: Codeunit "LLM Budget Monitor ori";
        InputTokens: BigInteger;
        OutputTokens: BigInteger;
        TokensBefore: BigInteger;
        Tokens: BigInteger;
        Cost: Decimal;
        CostBefore: Decimal;
        OldDate: Date;
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 100);
        Listener.AddLine(LineTok, ModelTok);
        OldDate := PreviousMonthDate();
        SeedEntry(ModelTok, OldDate, 70, 70, 'ISK');
        SeedEntry(ModelTok, OldDate, 70, 70, 'ISK');
        Monitor.TotalsUpTo(ModelTok, 'ISK', OldDate, 9223372036854775807L, TokensBefore, CostBefore);
        BindSubscription(Listener);
        Compression.Compress();
        UnbindSubscription(Listener);
        UsageLog.SetRange("Language Model Code", ModelTok);
        Assert.AreEqual(0, UsageLog.Count(), 'Detail compressed.');
        Daily.SetRange("Language Model Code", ModelTok);
        Assert.AreEqual(1, Daily.Count(), 'One daily total.');
        Monitor.TotalsUpTo(ModelTok, 'ISK', OldDate, 9223372036854775807L, Tokens, Cost);
        Assert.AreEqual(CostBefore, Cost, 'Cost unchanged.');
        Assert.AreEqual(TokensBefore, Tokens, 'Tokens unchanged.');
        Compression.MonthTotals(ModelTok, 'ISK', OldDate, InputTokens, OutputTokens, Cost);
        Assert.AreEqual(140, Cost, 'Month total by date.');
        Assert.AreEqual(0, Listener.Count(), 'Compression reports nothing.');
    end;

    [Test]
    procedure AC04_DailyTotalsCountInTheMonth()
    var
        Daily: Record "LLM Usage Daily ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 100);
        Daily."Call Date" := Today();
        Daily."Language Model Code" := ModelTok;
        Daily."Currency Code" := 'ISK';
        Daily."Input Tokens" := 95;
        Daily.Cost := 95;
        Daily.Insert(true);
        BindSubscription(Listener);
        Save(ModelTok, 5);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'Compressed usage is part of the total.');
        Assert.AreEqual(95, Listener.ValuesOf(1).GetDecimal('amountBefore'), 'Before includes the daily total.');
    end;

    [Test]
    procedure AC05_ContainedListenerFailure_EntryKept()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Listener.SetFailure(true, false);
        BindSubscription(Listener);
        Save(ModelTok, 20);
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'Reported.');
        Assert.AreEqual(1, Entries(ModelTok), 'The usage entry is kept.');
    end;

    [Test]
    procedure AC05_ListenerFails_ErrorReachesCaller_EntryRolledBack()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Commit();
        Listener.SetFailure(false, true);
        BindSubscription(Listener);
        asserterror Save(ModelTok, 20);
        Assert.ExpectedError('LLM218 listener failure');
        UnbindSubscription(Listener);
        Assert.AreEqual(0, Entries(ModelTok), 'Rolled back with the transaction.');
        Cleanup();
    end;

    [Test]
    procedure AC05_CallerRollsBack_NoEntryAndNoListenerWrite()
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Commit();
        Listener.SetWriteMarker();
        BindSubscription(Listener);
        asserterror SaveThenFail();
        UnbindSubscription(Listener);
        Assert.AreEqual(1, Listener.Count(), 'The event was reported inside the transaction.');
        Assert.AreEqual(0, Entries(ModelTok), 'No usage entry.');
        Assert.IsFalse(Listener.MarkerExists(), 'What the listener wrote is gone too.');
        Cleanup();
    end;

    [Test]
    procedure Rule_NothingToReport()
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        Initialize();
        BindSubscription(Listener);
        // No stored settings.
        Save(ModelTok, 1000);
        // An incomplete setting never matches.
        AddSetting(LineTok, "LLM Budget Limit Type ori"::" ", 0);
        Save(ModelTok, 1000);
        // Zero tokens and no language model code.
        AddSetting(Line2Tok, "LLM Budget Limit Type ori"::Tokens, 1);
        Save(OtherTok, 0);
        Save('', 1000);
        // Recording off: no entry and no event.
        UsageSetup.Get();
        UsageSetup."Record Usage" := false;
        UsageSetup.Modify();
        Save(OtherTok, 1000);
        UnbindSubscription(Listener);
        Assert.AreEqual(0, Listener.Count(), 'Nothing is reported.');
        Assert.AreEqual(1, Entries(OtherTok), 'Only the zero token entry; recording off saved nothing.');
    end;

    [Test]
    procedure AC02_RealPromptCall_ReportedOnce()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Usage: Codeunit "LLM Usage Recorder ori";
        Provider: Interface "Bifrost LangModel Provider ori";
        ProviderType: Enum "Bifrost LangModel Prov. ori";
        FakeKey: SecretText;
        FakeKeyText: Text;
        Attempt: Integer;
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 125);
        LanguageModel.Get(ModelTok);
        TempArgument."Language Model SystemId" := LanguageModel.SystemId;
        TempArgument.Model := LanguageModel.Model;
        TempArgument."Base URL" := 'https://example.invalid';
        TempArgument."Max Tokens" := 1000;
        TempArgument."Timeout Ms" := 1000;
        FakeKeyText := 'X-FAKE-KEY-NOT-A-CREDENTIAL';
        FakeKey := FakeKeyText;
        TempArgument.SetApiKey(FakeKey);
        TempArgument.SetPayload('{"messages":[{"role":"user","content":"test"}]}');
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::CompletePrompt;
        Provider := ProviderType::"Custom LLM";
        Mock.Configure('{"choices":[{"message":{"role":"assistant","content":"ok"}}],"usage":{"prompt_tokens":100,"completion_tokens":25}}', 200, false);
        Commit();
        BindSubscription(Mock);
        BindSubscription(Listener);
        // Two calls in one transaction: the second sees the first and reports nothing.
        for Attempt := 1 to 2 do begin
            Usage.BeginScope();
            Provider.Execute(TempArgument);
            Usage.EndScope();
        end;
        UnbindSubscription(Listener);
        UnbindSubscription(Mock);
        Assert.AreEqual(2, Mock.GetCalls(), 'Both calls were made.');
        Assert.AreEqual(1, Listener.Count(), 'Reported once.');
        Assert.AreEqual(125, Listener.ValuesOf(1).GetInteger('tokens'), 'Input and output.');
        Cleanup();
    end;

    [Test]
    procedure AC06_GetSample_RealExample_NothingChanged()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        UsageLog: Record "LLM Usage Log ori";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
        BudgetEvent: Interface "Bifrost Event ori";
        Values: JsonObject;
        Data: JsonObject;
        Before: Integer;
    begin
        Initialize();
        BudgetEvent := EventType::"Budget Reached";
        UsageLog.DeleteAll();
        Assert.IsFalse(BudgetEvent.GetSample('', MainRecord, Values), 'No usage: no sample.');
        Save(ModelTok, 30);
        Save(ModelTok, 12);
        Before := UsageLog.Count();
        Assert.IsTrue(BudgetEvent.GetSample('', MainRecord, Values), 'A real example.');
        Assert.AreEqual(Before, UsageLog.Count(), 'Nothing is written.');
        MainRecord.SetTable(LanguageModel);
        Assert.AreEqual(ModelTok, LanguageModel.Code, 'Main record.');
        Assert.AreEqual(30, Values.GetInteger('tokensBefore'), 'Before the newest entry.');
        Assert.AreEqual(42, Values.GetInteger('tokens'), 'After the newest entry.');
        Data.Add('event', 'kept');
        BudgetEvent.BuildRequest('', MainRecord, Values, Data);
        Assert.AreEqual('kept', Data.GetText('event'), 'The caller''s fields stay.');
        Assert.AreEqual(42, Data.GetInteger('tokens'), 'Event values are added.');
    end;

    [Test]
    procedure AC07_Settings_RoundTripAndRefusals()
    var
        Setting: Record "LLM Budget Setting ori";
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
        Settings: JsonObject;
    begin
        Initialize();
        Setup := EventType::"Budget Reached";
        Refused(Setup, '{"limitType":"Cost"}', 'limit');
        Refused(Setup, '{"limit":5}', 'limit');
        Refused(Setup, '{"limitType":"cost","limit":5}', 'limitType');
        Refused(Setup, '{"limitType":1,"limit":5}', 'limitType');
        Refused(Setup, '{"limitType":"Cost","limit":0}', 'limit');
        Refused(Setup, '{"limitType":"Cost","limit":-1}', 'limit');
        Refused(Setup, '{"limitType":"Cost","limit":"5"}', 'limit');
        Refused(Setup, '{"limitType":"Cost","limit":5,"period":"week"}', 'period');
        Refused(Setup, '{"limitType":"Tokens","limit":1.5}', '');
        Assert.IsFalse(Setting.Get(LineTok), 'Nothing was saved.');
        Settings.ReadFrom('{"limitType":"Cost","limit":2.5}');
        Setup.SetSettings(LineTok, Settings);
        Settings.ReadFrom('{"limit":7}');
        Setup.SetSettings(LineTok, Settings);
        Clear(Settings);
        Setup.GetSettings(LineTok, Settings);
        Assert.AreEqual('Cost', Settings.GetText('limitType'), 'A name left out keeps its value.');
        Assert.AreEqual(7, Settings.GetDecimal('limit'), 'limit');
        Setup.DeleteSettings(LineTok);
        Assert.IsFalse(Setting.Get(LineTok), 'Deleted.');
        Setup.DeleteSettings(LineTok);
    end;

    [Test]
    procedure AC07_SummaryAndCheckMatch()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
        Values: JsonObject;
        Missing: Text;
        Complete: Text;
        IsMatch: Boolean;
    begin
        Initialize();
        Setup := EventType::"Budget Reached";
        Missing := Setup.GetSummary(LineTok);
        Assert.AreNotEqual('', Missing, 'Says that the limit is missing.');
        Values.ReadFrom('{"amountBefore":0,"amount":10,"tokensBefore":0,"tokens":10}');
        IsMatch := true;
        Setup.CheckMatch(LineTok, MainRecord, Values, IsMatch);
        Assert.IsFalse(IsMatch, 'No settings: no match.');
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Complete := Setup.GetSummary(LineTok);
        Assert.IsTrue(StrPos(Complete, '10') > 0, 'Shows the limit.');
        Assert.AreNotEqual(Missing, Complete, 'No longer missing.');
        IsMatch := true;
        Setup.CheckMatch(LineTok, MainRecord, Values, IsMatch);
        Assert.IsTrue(IsMatch, 'Passed.');
        IsMatch := false;
        Setup.CheckMatch(LineTok, MainRecord, Values, IsMatch);
        Assert.IsFalse(IsMatch, 'Never turns false into true.');
        UsageSetup.Get();
        UsageSetup."Record Usage" := false;
        UsageSetup.Modify();
        Assert.IsTrue(StrLen(Setup.GetSummary(LineTok)) > StrLen(Complete), 'Says that recording is off.');
    end;

    [Test]
    [HandlerFunctions('BudgetSetupModalHandler')]
    procedure AC07_SetupPage_SameChecksAsInterface()
    var
        Setting: Record "LLM Budget Setting ori";
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::" ", 0);
        Commit();
        Setup := EventType::"Budget Reached";
        Setup.OpenSetup(LineTok);
        Setting.Get(LineTok);
        Assert.AreEqual(Setting."Limit Type"::Tokens, Setting."Limit Type", 'Limit type.');
        Assert.AreEqual(500, Setting."Limit", 'Limit.');
        Cleanup();
    end;

    [ModalPageHandler]
    procedure BudgetSetupModalHandler(var BudgetSetup: TestPage "LLM Budget Setup ori")
    begin
        asserterror BudgetSetup."Limit".SetValue(0);
        BudgetSetup."Limit Type".SetValue("LLM Budget Limit Type ori"::Tokens);
        asserterror BudgetSetup."Limit".SetValue(1.5);
        BudgetSetup."Limit".SetValue(500);
        BudgetSetup.OK().Invoke();
    end;

    [Test]
    [HandlerFunctions('NewLineModalHandler')]
    procedure AC07_OpenSetup_NewLineGetsAnEmptySetting()
    var
        Setting: Record "LLM Budget Setting ori";
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        Initialize();
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Cost, 1);
        Commit();
        Setup := EventType::"Budget Reached";
        Setup.OpenSetup(Line2Tok);
        Assert.IsTrue(Setting.Get(Line2Tok), 'The card opened on the new line.');
        Assert.IsFalse(Setting.IsComplete(), 'Empty: it never matches.');
        Setting.Get(LineTok);
        Assert.AreEqual(1, Setting."Limit", 'The other line is untouched.');
        Cleanup();
    end;

    [ModalPageHandler]
    procedure NewLineModalHandler(var BudgetSetup: TestPage "LLM Budget Setup ori")
    begin
        BudgetSetup.OK().Invoke();
    end;

    [Test]
    procedure AC07_RestrictedUser_ReportedButCannotChangeSettings()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        MainRecord: RecordRef;
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
        BudgetEvent: Interface "Bifrost Event ori";
        Values: JsonObject;
        Settings: JsonObject;
    begin
        Initialize();
        Setup := EventType::"Budget Reached";
        AddSetting(LineTok, "LLM Budget Limit Type ori"::Tokens, 10);
        Listener.AddLine(LineTok, ModelTok);
        PrepareArgument(ModelTok, TempArgument);
        // Committed: asserterror rolls back, and the refused delete needs the row to be there.
        Commit();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('LLM218 Reader ori');
        BindSubscription(Listener);
        // The caller has no read right on the usage log or the language models.
        SaveArgument(TempArgument, 20);
        UnbindSubscription(Listener);
        BudgetEvent := EventType::"Budget Reached";
        Assert.IsFalse(BudgetEvent.GetSample('', MainRecord, Values), 'No sample without read right on the usage log.');
        Setup.GetSettings(LineTok, Settings);
        Settings.Replace('limit', 99);
        AssertNoWriteRight();
        asserterror Setup.SetSettings(LineTok, Settings);
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        asserterror Setup.DeleteSettings(LineTok);
        Assert.ExpectedErrorCode('DB:ClientDeleteDenied');
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(1, Listener.LineMatches(LineTok), 'Reported for a user without usage read rights.');
        Cleanup();
    end;

    [Test]
    procedure AC07_UsageAdmin_ChangesSettings()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        EventType: Enum "Bifrost Event Type ori";
        Setup: Interface "Bifrost Event Setup ori";
        Settings: JsonObject;
    begin
        Initialize();
        Setup := EventType::"Budget Reached";
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST LLM Use ori');
        Settings.ReadFrom('{"limitType":"Cost","limit":5}');
        Setup.SetSettings(LineTok, Settings);
        Clear(Settings);
        Setup.GetSettings(LineTok, Settings);
        Setup.DeleteSettings(LineTok);
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(5, Settings.GetDecimal('limit'), 'Saved and read by a usage admin.');
    end;

    local procedure AssertNoWriteRight()
    var
        Setting: Record "LLM Budget Setting ori";
        UsageLog: Record "LLM Usage Log ori";
    begin
        Assert.IsFalse(UsageLog.ReadPermission(), 'The restricted user cannot read the usage log.');
        Assert.IsFalse(Setting.WritePermission(), 'The restricted user cannot write settings.');
    end;

    local procedure Refused(Setup: Interface "Bifrost Event Setup ori"; Json: Text; NamedInMessage: Text)
    var
        Settings: JsonObject;
    begin
        Settings.ReadFrom(Json);
        asserterror Setup.SetSettings(LineTok, Settings);
        if NamedInMessage <> '' then
            Assert.ExpectedError(NamedInMessage);
    end;

    local procedure Initialize()
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        UnbindSubscription(Listener);
        UnbindSubscription(Mock);
        Clear(Mock);
        Listener.Reset();
        Cleanup();
        if not UsageSetup.Get() then begin
            UsageSetup.Init();
            UsageSetup.Insert();
        end;
        UsageSetup."Compress After Days" := 1;
        UsageSetup."Keep User in Daily Totals" := false;
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        AddModel(ModelTok);
        AddModel(OtherTok);
    end;

    local procedure Cleanup()
    var
        UsageLog: Record "LLM Usage Log ori";
        Daily: Record "LLM Usage Daily ori";
        Setting: Record "LLM Budget Setting ori";
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        UsageLog.DeleteAll();
        Daily.DeleteAll();
        Setting.DeleteAll();
        LanguageModel.SetFilter(Code, '%1|%2', ModelTok, OtherTok);
        LanguageModel.DeleteAll();
    end;

    local procedure AddModel(ModelCode: Code[20])
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        LanguageModel.Init();
        LanguageModel.Code := ModelCode;
        LanguageModel."Chat Provider" := LanguageModel."Chat Provider"::"Custom LLM";
        LanguageModel.Model := 'x-budget-model';
        LanguageModel."Base URL" := 'https://example.invalid';
        // One token costs one, so cost and tokens read the same.
        LanguageModel."Input Price per 1M" := 1000000;
        LanguageModel."Output Price per 1M" := 1000000;
        LanguageModel."Usage Currency Code" := 'ISK';
        LanguageModel.Insert();
    end;

    local procedure AddSetting(SetupCode: Code[20]; LimitType: Enum "LLM Budget Limit Type ori"; Limit: Decimal)
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        Setting."Setup Code" := SetupCode;
        Setting."Limit Type" := LimitType;
        Setting."Limit" := Limit;
        Setting.Insert();
    end;

    /// <summary>Records one successful call through the production recorder.</summary>
    local procedure Save(ModelCode: Code[20]; Tokens: Integer)
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
    begin
        PrepareArgument(ModelCode, TempArgument);
        SaveArgument(TempArgument, Tokens);
    end;

    local procedure PrepareArgument(ModelCode: Code[20]; var TempArgument: Record "Bifrost Chat Argument ori" temporary)
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        if LanguageModel.Get(ModelCode) then
            TempArgument."Language Model SystemId" := LanguageModel.SystemId;
    end;

    local procedure SaveArgument(var TempArgument: Record "Bifrost Chat Argument ori" temporary; Tokens: Integer)
    var
        TempEntry: Record "LLM Usage Log ori" temporary;
        Usage: Codeunit "LLM Usage Recorder ori";
        Response: JsonObject;
        TokenUsage: JsonObject;
    begin
        TokenUsage.Add('input_tokens', Tokens);
        Response.Add('usage', TokenUsage);
        Usage.BeginScope();
        Usage.SetContext(TempArgument);
        Usage.BeginCall(TempEntry);
        Usage.FinishCall(TempEntry, Response, true, 200);
        Usage.EndScope();
    end;

    local procedure SaveThenFail()
    begin
        Save(ModelTok, 20);
        Error('LLM218 caller rollback');
    end;

    local procedure SeedEntry(ModelCode: Code[20]; CallDate: Date; Tokens: Integer; Cost: Decimal; CurrencyCode: Code[10])
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        UsageLog."Call Date" := CallDate;
        UsageLog."Language Model Code" := ModelCode;
        UsageLog."Input Tokens" := Tokens;
        UsageLog.Cost := Cost;
        UsageLog."Currency Code" := CurrencyCode;
        UsageLog.Insert(true);
    end;

    local procedure SeedSaved(var TempSaved: Record "LLM Usage Log ori" temporary; Tokens: Integer; CurrencyCode: Code[10])
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        SeedEntry(ModelTok, Today(), Tokens, Tokens, CurrencyCode);
        UsageLog.SetRange("Language Model Code", ModelTok);
        UsageLog.FindLast();
        TempSaved := UsageLog;
        TempSaved.Insert();
    end;

    local procedure Entries(ModelCode: Code[20]): Integer
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        UsageLog.SetRange("Language Model Code", ModelCode);
        exit(UsageLog.Count());
    end;

    local procedure PreviousMonthDate(): Date
    begin
        exit(CalcDate('<-CM-1M+9D>', Today()));
    end;
}
