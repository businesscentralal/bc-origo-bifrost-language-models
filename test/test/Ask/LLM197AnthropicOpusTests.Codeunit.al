namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;
using System.Upgrade;

/// <summary>
/// Issue 197: the Anthropic tool round after thinking blocks, the provider reason in the usage and Request Log rows,
/// one Request Log row per provider round, the usage record row, and usage recording off by default.
/// Answered by LLM 197 Anthropic Mock; no credentials, no network.
/// </summary>
codeunit 96177 "LLM 197 Anthropic Opus Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        SecretMarkerTok: Label 'Z9Q7-oinn197', Locked = true;

    [Test]
    procedure Round2_ReplaysThinkingContentSystemAndTools()
    var
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Round1Content: Text;
        Round2Assistant: Text;
        Round1Tools: Text;
        Round2Tools: Text;
        Request1: JsonObject;
        Request2: JsonObject;
        Messages: JsonArray;
        Token: JsonToken;
        Reply: Text;
    begin
        // Story #197 AC06a | Risk: round 2 rebuilds the prefix a thinking signature is bound to.
        Initialize();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(200, EndTurnBody());
        Reply := RunToolRound(Mock);
        Assert.IsTrue(Reply.Contains('done'), 'Round 2 completes with a reply: ' + Reply);
        Request1 := Mock.GetRequest(1);
        Request2 := Mock.GetRequest(2);
        if Request1.Get('tools', Token) then
            Token.WriteTo(Round1Tools);
        if Request2.Get('tools', Token) then
            Token.WriteTo(Round2Tools);
        Assert.AreEqual(Round1Tools, Round2Tools, 'Round 2 sends the tools round 1 sent.');
        Assert.AreEqual(Request1.GetText('system'), Request2.GetText('system'), 'Round 2 sends the same system prompt.');
        Round1Content := ToolUseContentText();
        Request2.Get('messages', Token);
        Messages := Token.AsArray();
        Messages.Get(1, Token);
        Token.AsObject().Get('content', Token);
        Token.WriteTo(Round2Assistant);
        Assert.AreEqual(Round1Content, Round2Assistant, 'The assistant content, thinking block and signature included, is replayed byte for byte.');
    end;

    [Test]
    procedure Round2_400_ReasonInUsageRowRequestLogAndReply()
    var
        UsageLog: Record "LLM Usage Log ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Reply: Text;
    begin
        // Story #197 AC03/AC06b | Risk: the provider reason is invisible after a 400.
        Initialize();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(400, '{"type":"error","error":{"type":"invalid_request_error","message":"messages 1 content 0 invalid input ' + SecretMarkerTok + '"}}');
        Reply := RunToolRound(Mock);
        Assert.IsTrue(Reply.Contains('invalid_request_error'), 'The user sees the provider error type: ' + Reply);
        Assert.IsTrue(Reply.Contains('invalid input'), 'The user sees the redacted reason: ' + Reply);
        Assert.IsFalse(Reply.Contains(SecretMarkerTok), 'Unlisted provider text stays redacted.');
        UsageLog.FindLast();
        Assert.IsFalse(UsageLog.Success, 'The failed round is a failed usage row.');
        Assert.IsTrue(Format(UsageLog."Error Code").Contains('HTTP_400'), 'Status in the error code: ' + UsageLog."Error Code");
        Assert.IsTrue(UsageLog."Error Reason".Contains('invalid_request_error'), 'Type in the reason: ' + UsageLog."Error Reason");
        Assert.IsTrue(UsageLog."Error Reason".Contains('invalid input'), 'Message in the reason: ' + UsageLog."Error Reason");
        Assert.IsFalse(UsageLog."Error Reason".Contains(SecretMarkerTok), 'No unlisted provider text.');
        Assert.IsTrue(UsageLog."Call Request Log Entry No." > 0, 'The usage row points at its call row.');
        Assert.AreEqual('400', RowText(UsageLog."Call Request Log Entry No.", 8), 'The call row carries the status.');
        Assert.IsTrue(RowText(UsageLog."Call Request Log Entry No.", 11).Contains('invalid_request_error'), 'The call row carries the type: ' + RowText(UsageLog."Call Request Log Entry No.", 11));
        Assert.IsTrue(RowText(UsageLog."Call Request Log Entry No.", 11).Contains('invalid input'), 'The call row carries the message.');
        Assert.AreEqual('messages', RowText(UsageLog."Call Request Log Entry No.", 3), 'The failed call has its own row.');
    end;

    [Test]
    procedure SignatureError400_RetriesOnceWithoutThinking()
    var
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Request: JsonObject;
        RequestText: Text;
        Reply: Text;
    begin
        // Story #197 AC02/AC06c | Risk: a signature 400 ends the chat, or retries forever.
        Initialize();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(400, SignatureErrorBody());
        Mock.Enqueue(200, EndTurnBody());
        Reply := RunToolRound(Mock);
        Assert.AreEqual(3, Mock.GetCallCount(), 'Round 1, round 2, exactly one stripped retry.');
        Assert.IsTrue(Reply.Contains('done'), 'The retry completes the round: ' + Reply);
        Request := Mock.GetRequest(2);
        Request.WriteTo(RequestText);
        Assert.IsTrue(RequestText.Contains('"thinking"'), 'Round 2 first carries the thinking block.');
        Request := Mock.GetRequest(3);
        Request.WriteTo(RequestText);
        Assert.IsFalse(RequestText.Contains('"thinking"'), 'The retry carries no thinking block.');
        Assert.IsTrue(RequestText.Contains('tool_use'), 'The retry keeps the tool_use block.');
        Assert.IsTrue(RequestText.Contains('tool_result'), 'The retry keeps the tool result.');
    end;

    [Test]
    procedure SignatureError400_SecondFailureIsNotRetried()
    var
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Reply: Text;
    begin
        // Story #197 AC06c | Risk: retry loop.
        Initialize();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(400, SignatureErrorBody());
        Reply := RunToolRound(Mock);
        Assert.AreEqual(3, Mock.GetCallCount(), 'One retry only.');
        Assert.IsTrue(Reply.Contains('invalid_request_error'), 'The failure is reported: ' + Reply);
    end;

    [Test]
    procedure EveryRound_OwnRequestLogRow_SuccessAndFailure()
    var
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Before: Integer;
        Rows: List of [BigInteger];
    begin
        // Story #197 AC04/AC06d | Risk: a failed round is invisible. Request debug mode is off here.
        Initialize();
        Before := CallRows().Count();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(500, '{"type":"error","error":{"type":"api_error","message":"internal failure"}}');
        RunToolRound(Mock);
        Rows := CallRows();
        Assert.AreEqual(Before + 2, Rows.Count(), 'One row per provider round.');
        Assert.AreEqual('200', RowText(Rows.Get(Rows.Count() - 1), 8), 'The successful round has its row.');
        Assert.IsTrue(RowText(Rows.Get(Rows.Count() - 1), 6).Contains('/v1/messages'), 'URL kept.');
        Assert.AreEqual('500', RowText(Rows.Get(Rows.Count()), 8), 'The failed round has its row.');
        Assert.AreEqual(Format(false), RowText(Rows.Get(Rows.Count()), 10), 'Marked failed.');
    end;

    [Test]
    procedure UsageLogPage_DistinguishesUsageRecordFromProviderCall()
    var
        UsageLogPage: TestPage "LLM Usage Log ori";
        SavedLanguage: Integer;
    begin
        // Story #197 AC05 | Risk: the page shows an ambiguous Request Log Entry No. and hides the provider call.
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        UsageLogPage.OpenView();
        Assert.IsTrue(UsageLogPage."Request Log Entry No.".Visible(), 'Usage record entry control is on the page (1033).');
        Assert.IsTrue(UsageLogPage."Call Request Log Entry No.".Visible(), 'Provider call entry control is on the page (1033).');
        Assert.AreEqual('Usage Record Entry No.', UsageLogPage."Request Log Entry No.".Caption(), 'Page caption of the own-row field (1033).');
        Assert.AreEqual('Provider Call Entry No.', UsageLogPage."Call Request Log Entry No.".Caption(), 'Page caption of the call reference (1033).');
        UsageLogPage.Close();
        GlobalLanguage(1039);
        UsageLogPage.OpenView();
        Assert.IsTrue(UsageLogPage."Request Log Entry No.".Visible(), 'Usage record entry control is on the page (1039).');
        Assert.IsTrue(UsageLogPage."Call Request Log Entry No.".Visible(), 'Provider call entry control is on the page (1039).');
        Assert.AreEqual('Færslunr. notkunarskrár', UsageLogPage."Request Log Entry No.".Caption(), 'Page caption of the own-row field (1039).');
        Assert.AreEqual('Færslunr. kalls til veitanda', UsageLogPage."Call Request Log Entry No.".Caption(), 'Page caption of the call reference (1039).');
        UsageLogPage.Close();
        GlobalLanguage(SavedLanguage);
    end;

    [Test]
    procedure UsageRow_IsARecord_NoMethod_LinksCall()
    var
        UsageLog: Record "LLM Usage Log ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
    begin
        // Story #197 AC05/AC06e | Risk: the usage row reads as a POST.
        Initialize();
        Mock.Enqueue(200, ToolUseBody());
        Mock.Enqueue(200, EndTurnBody());
        RunToolRound(Mock);
        UsageLog.FindLast();
        Assert.AreEqual('', RowText(UsageLog."Request Log Entry No.", 7), 'The usage record has no HTTP method.');
        Assert.AreNotEqual('messages', RowText(UsageLog."Request Log Entry No.", 3), 'Described as a usage record, not as the call: ' + RowText(UsageLog."Request Log Entry No.", 3));
        Assert.IsTrue(RowText(UsageLog."Request Log Entry No.", 3).Contains(Format(UsageLog."Call Request Log Entry No.")), 'Names the call entry.');
        Assert.IsTrue(UsageLog."Call Request Log Entry No." > 0, 'Links the call row.');
        Assert.AreEqual('POST', RowText(UsageLog."Call Request Log Entry No.", 7), 'The call row is the POST.');
    end;

    [Test]
    procedure Auth401_BodyStaysHidden()
    var
        UsageLog: Record "LLM Usage Log ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Reply: Text;
        CallText: Text;
    begin
        // Story #197 AC06f | Risk: an authentication body leaks into the rows or the reply.
        Initialize();
        Mock.Enqueue(401, '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key ' + SecretMarkerTok + '"}}');
        Reply := RunPlainRound(Mock);
        Assert.IsFalse(Reply.Contains(SecretMarkerTok), 'No marker in the reply.');
        UsageLog.FindLast();
        Assert.IsFalse(UsageLog."Error Reason".Contains(SecretMarkerTok), 'No marker in the usage row.');
        Assert.IsFalse(UsageLog."Error Reason".Contains('x-api-key'), 'No authentication reason in the usage row.');
        CallText := RowText(UsageLog."Call Request Log Entry No.", 11);
        Assert.IsFalse(CallText.Contains(SecretMarkerTok), 'No marker in the call row.');
        Assert.IsFalse(CallText.Contains('x-api-key'), 'No authentication reason in the call row.');
        Assert.IsTrue(CallText.Contains('HTTP_401'), 'Status kept.');
    end;

    [Test]
    procedure UsageRecording_OffByDefault_NoUsageRowNoUsageRequestLog()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        UsageLog: Record "LLM Usage Log ori";
        Install: Codeunit "Copilot Install ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
        UsageBefore: Integer;
        CallBefore: Integer;
        UsageRecordBefore: Integer;
    begin
        // Story #197 AC08 | Risk: usage is recorded without the administrator switching it on.
        Initialize();
        UsageSetup.DeleteAll();
        Install.InitUsageSetup();
        UsageSetup.Get();
        Assert.IsFalse(UsageSetup."Record Usage", 'Fresh install: recording is off.');

        UsageBefore := UsageLog.Count();
        CallBefore := CallRows().Count();
        UsageRecordBefore := TotalRows();
        Mock.Enqueue(200, EndTurnBody());
        RunPlainRound(Mock);
        Assert.AreEqual(UsageBefore, UsageLog.Count(), 'Off: no usage row.');
        Assert.AreEqual(UsageRecordBefore + 1, TotalRows(), 'Off: only the provider-call row, no usage record row.');
        Assert.AreEqual(CallBefore + 1, CallRows().Count(), 'Off: the provider-call row is still written.');

        UsageSetup.Get();
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Clear(Mock);
        Mock.Enqueue(200, EndTurnBody());
        RunPlainRound(Mock);
        Assert.AreEqual(UsageBefore + 1, UsageLog.Count(), 'On: one usage row per call.');
        Assert.AreEqual(UsageRecordBefore + 3, TotalRows(), 'On: call row plus one usage record row.');

        UsageSetup.Get();
        UsageSetup."Record Usage" := false;
        UsageSetup.Modify();
        Clear(Mock);
        Mock.Enqueue(200, EndTurnBody());
        RunPlainRound(Mock);
        Assert.AreEqual(UsageBefore + 1, UsageLog.Count(), 'Off again: no further row.');
        Assert.AreEqual(UsageRecordBefore + 4, TotalRows(), 'Off again: one more call row, no usage record row.');
    end;

    [Test]
    procedure AC03_Prompt500_ReasonInReplyUsageAndCallLog()
    begin
        VerifySharedFailure(500, false);
    end;

    [Test]
    procedure AC03_Prompt503_ReasonInReplyUsageAndCallLog()
    begin
        VerifySharedFailure(503, false);
    end;

    [Test]
    procedure AC03_Chat500_ReasonInReplyUsageAndCallLog()
    begin
        VerifySharedFailure(500, true);
    end;

    [Test]
    procedure AC03_Chat503_ReasonInReplyUsageAndCallLog()
    begin
        VerifySharedFailure(503, true);
    end;

    [Test]
    procedure AC03_Prompt401_BodyStaysHidden()
    begin
        VerifySharedFailure(401, false);
    end;

    [Test]
    procedure AC03_Chat403_BodyStaysHidden()
    begin
        VerifySharedFailure(403, true);
    end;

    local procedure VerifySharedFailure(Status: Integer; IsChat: Boolean)
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        TempMessageArgument: Record "Message Argument ori" temporary;
        UsageLog: Record "LLM Usage Log ori";
        Client: Codeunit "LangModel API Client ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Usage: Codeunit "LLM Usage Recorder ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
        Request: JsonObject;
        Response: JsonObject;
        EmptyKey: SecretText;
        ActualStatus: Integer;
        Reason: Text;
        ProviderCode: Text;
        ResponseText: Text;
        CallText: Text;
    begin
        // Story #197 AC03 | Risk: 5xx loses diagnostics while authentication bodies or arbitrary tokens escape.
        Initialize();
        SetUpArgument(TempArgument);
        Usage.SetContext(TempArgument);
        Mock.Enqueue(Status, '{"error":{"type":"api_error","message":"internal server error ' + SecretMarkerTok + '"}}');
        BindSubscription(Mock);
        Usage.BeginScope();
        if IsChat then begin
            asserterror Response := Client.SendToEndpoint('https://example.invalid/chat/completions', 'Authorization', EmptyKey, 1000, Request);
            Assert.IsTrue(Client.GetLastChatFailure(ActualStatus, Reason, ProviderCode), 'Chat exposes failure metadata.');
            Assert.AreEqual(Status, ActualStatus, 'Chat preserves the HTTP status.');
            Client.LogLastRequest();
            Response := ProviderBase.BuildPromptError(ActualStatus, false, ProviderCode, Reason);
        end else
            Response := Client.SendPromptToEndpoint('https://example.invalid/prompt', 'Authorization', EmptyKey, 1000, Request);
        Usage.EndScope();
        UnbindSubscription(Mock);
        Assert.AreEqual(1, Mock.GetCallCount(), 'Exactly one mocked provider call.');
        ProviderBase.RespondPromptError(TempMessageArgument, Response);
        ResponseText := TempMessageArgument.GetResponseText();
        UsageLog.FindLast();
        Assert.AreEqual(Status, Response.GetInteger('providerStatus'), 'The reply preserves the HTTP status.');
        Assert.IsFalse(UsageLog.Success, 'The failed call records failure.');
        Assert.IsTrue(UsageLog."Call Request Log Entry No." > 0, 'The usage record links its call.');
        Assert.AreEqual(Format(Status, 0, 9), RowText(UsageLog."Call Request Log Entry No.", 8), 'The call log preserves the status.');
        CallText := RowText(UsageLog."Call Request Log Entry No.", 11);
        if Status in [401, 403] then begin
            Assert.IsFalse(ResponseText.Contains('internal server error'), 'Authentication reply hides the provider body.');
            Assert.IsFalse(UsageLog."Error Reason".Contains('internal server error'), 'Authentication usage hides the provider body.');
            Assert.IsFalse(CallText.Contains('internal server error'), 'Authentication call log hides the provider body.');
        end else begin
            Assert.IsTrue(Response.GetText('providerReason').Contains('internal server error'), 'The reply includes a safe 5xx reason.');
            Assert.IsTrue(UsageLog."Error Reason".Contains('internal server error'), 'Usage includes the safe 5xx reason.');
            Assert.IsTrue(CallText.Contains('internal server error'), 'The call log includes the safe 5xx reason.');
            Assert.IsTrue(Format(UsageLog."Error Code").Contains('API_ERROR'), 'Usage includes the provider error type.');
            Assert.IsTrue(CallText.Contains('api_error'), 'The call log includes the provider error type.');
        end;
        Assert.IsFalse(ResponseText.Contains(SecretMarkerTok), 'Arbitrary provider tokens never enter the reply.');
        Assert.IsFalse(UsageLog."Error Reason".Contains(SecretMarkerTok), 'Arbitrary provider tokens never enter usage.');
        Assert.IsFalse(CallText.Contains(SecretMarkerTok), 'Arbitrary provider tokens never enter the call log.');
    end;

    [Test]
    procedure AC08_FreshInstall_EnabledChoiceSurvivesMigration()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        Install: Codeunit "Copilot Install ori";
        Upgrade: Codeunit "Copilot Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // Story #197 AC08 | Assumption: test the install/upgrade usage steps; real version transition is separate evidence.
        Initialize();
        RemoveUsageOffTag();
        UsageSetup.DeleteAll();
        Install.InitUsageSetupForInstall();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag('ORI-LM-197-USAGE-RECORDING-OFF'), 'Fresh install completes the legacy migration.');
        UsageSetup.Get();
        Assert.IsFalse(UsageSetup."Record Usage", 'Fresh install defaults off.');
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Install.InitUsageSetup();
        Upgrade.SetUsageRecordingOff();
        UsageSetup.Get();
        Assert.IsTrue(UsageSetup."Record Usage", 'A later upgrade preserves the administrator enable.');
    end;

    [Test]
    procedure AC08_LegacyMigration_RunsOnceAndKeepsUsageRows()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        UsageLog: Record "LLM Usage Log ori";
        Install: Codeunit "Copilot Install ori";
        Upgrade: Codeunit "Copilot Upgrade ori";
        Mock: Codeunit "LLM 197 Anthropic Mock";
        RowsBefore: Integer;
    begin
        // Story #197 AC08 | Risk: install stamp bypasses legacy migration or migration removes existing usage.
        Initialize();
        Mock.Enqueue(200, EndTurnBody());
        RunPlainRound(Mock);
        RowsBefore := UsageLog.Count();
        RemoveUsageOffTag();
        Install.InitUsageSetup();
        Upgrade.SetUsageRecordingOff();
        UsageSetup.Get();
        Assert.IsFalse(UsageSetup."Record Usage", 'Legacy company gets the new default once.');
        Assert.AreEqual(RowsBefore, UsageLog.Count(), 'Existing usage rows remain.');
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Upgrade.SetUsageRecordingOff();
        UsageSetup.Get();
        Assert.IsTrue(UsageSetup."Record Usage", 'An explicit enable survives subsequent upgrades.');
    end;

    local procedure RemoveUsageOffTag()
    var
        UpgradeTags: RecordRef;
    begin
        // Microsoft Upgrade Tags is internal; remove only this company's migration fixture through its table ID.
        UpgradeTags.Open(9999);
        UpgradeTags.Field(1).SetRange('ORI-LM-197-USAGE-RECORDING-OFF');
        UpgradeTags.Field(3).SetRange(CompanyName());
        UpgradeTags.DeleteAll();
    end;

    local procedure Initialize()
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        UsageSetup.EnsureDefault();
        UsageSetup.Get();
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Commit();
    end;

    local procedure RowText(EntryNo: BigInteger; FieldNumber: Integer): Text
    var
        RowRef: RecordRef;
    begin
        RowRef.Open(Database::"Request Log ori");
        RowRef.Field(1).SetRange(EntryNo);
        if not RowRef.FindFirst() then
            exit('<missing>');
        exit(Format(RowRef.Field(FieldNumber).Value));
    end;

    /// <summary>Entry numbers of the provider-call rows (operation "messages"), oldest first.</summary>
    local procedure CallRows() Rows: List of [BigInteger]
    var
        RowRef: RecordRef;
    begin
        RowRef.Open(Database::"Request Log ori");
        RowRef.Field(3).SetRange('messages');
        if RowRef.FindSet() then
            repeat
                Rows.Add(RowRef.Field(1).Value);
            until RowRef.Next() = 0;
    end;

    local procedure TotalRows(): Integer
    var
        RowRef: RecordRef;
    begin
        RowRef.Open(Database::"Request Log ori");
        exit(RowRef.Count());
    end;

    local procedure RunToolRound(var Mock: Codeunit "LLM 197 Anthropic Mock") Reply: Text
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Proxy: Codeunit "Anthropic LangModel Proxy ori";
        Usage: Codeunit "LLM Usage Recorder ori";
        Answer: JsonObject;
        State: JsonToken;
        First: Text;
    begin
        SetUpArgument(TempArgument);
        Usage.SetContext(TempArgument);
        BindSubscription(Mock);
        Usage.BeginScope();
        First := Proxy.SendChatMessage(TempArgument, ChatPayload());
        Answer.ReadFrom(First);
        Answer.Get('conversationState', State);
        Reply := Proxy.ContinueWithToolResults(TempArgument, State.AsValue().AsText(), '[{"id":"toolu_197","result":"{\"count\":3}"}]');
        Usage.EndScope();
        UnbindSubscription(Mock);
    end;

    local procedure RunPlainRound(var Mock: Codeunit "LLM 197 Anthropic Mock") Reply: Text
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Proxy: Codeunit "Anthropic LangModel Proxy ori";
        Usage: Codeunit "LLM Usage Recorder ori";
    begin
        SetUpArgument(TempArgument);
        Usage.SetContext(TempArgument);
        BindSubscription(Mock);
        Usage.BeginScope();
        Reply := Proxy.SendChatMessage(TempArgument, ChatPayload());
        Usage.EndScope();
        UnbindSubscription(Mock);
    end;

    local procedure ToolUseContentText() ContentText: Text
    var
        Body: JsonObject;
        Token: JsonToken;
    begin
        Body.ReadFrom(ToolUseBody());
        Body.Get('content', Token);
        Token.WriteTo(ContentText);
    end;

    local procedure ToolUseBody(): Text
    begin
        exit('{"content":[{"type":"thinking","thinking":"","signature":"SIG197"},{"type":"text","text":"Let me look."},{"type":"tool_use","id":"toolu_197","name":"who_am_i","input":{}}],"stop_reason":"tool_use","usage":{"input_tokens":10,"output_tokens":5}}');
    end;

    local procedure EndTurnBody(): Text
    begin
        exit('{"content":[{"type":"text","text":"done"}],"stop_reason":"end_turn","usage":{"input_tokens":12,"output_tokens":3}}');
    end;

    local procedure SignatureErrorBody(): Text
    begin
        exit('{"type":"error","error":{"type":"invalid_request_error","message":"messages 1 content 0 invalid signature in thinking block"}}');
    end;

    local procedure ChatPayload() PayloadText: Text
    var
        PayloadObject: JsonObject;
        Messages: JsonArray;
        Message: JsonObject;
        Allowed: JsonArray;
    begin
        Message.Add('role', 'user');
        Message.Add('content', 'Ask how many customers there are.');
        Messages.Add(Message);
        PayloadObject.Add('messages', Messages);
        PayloadObject.Add('model', 'claude-opus-5-5');
        PayloadObject.Add('systemPrompt', 'You are a test assistant.');
        Allowed.Add('who_am_i');
        PayloadObject.Add('allowedTools', Allowed);
        PayloadObject.WriteTo(PayloadText);
    end;

    local procedure SetUpArgument(var TempArgument: Record "Bifrost Chat Argument ori" temporary)
    var
        KeyText: Text;
        KeyValue: SecretText;
    begin
        KeyText := 'test-key';
        KeyValue := KeyText;
        TempArgument.Init();
        TempArgument."Base URL" := 'https://mock.test.local';
        TempArgument.Model := 'claude-opus-5-5';
        TempArgument.SetApiKey(KeyValue);
    end;
}
