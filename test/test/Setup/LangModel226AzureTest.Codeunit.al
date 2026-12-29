namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Tests that Test Connection for Azure OpenAI calls the address a chat uses and says what to check when it fails
/// (language-models#226). Prompt posts are answered by LLM 65 HTTP Mock. Every other outbound request is blocked.
/// </summary>
codeunit 96185 "LangModel 226 Azure Test"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Assert: Codeunit "Library Assert";
        ShownMessage: Text;
        AccessBodyTok: Label '{"error":{"code":"401","message":"Access denied due to invalid subscription key x226-dummy-fixture."}}', Locked = true;
        AccessEnuTok: Label 'The provider answered with HTTP status %1. Check the API key and that it belongs to the Azure OpenAI resource in Base URL.', Locked = true, Comment = '%1 = HTTP status';
        AccessIslTok: Label 'Veitandinn svaraði með HTTP-stöðu %1. Athugaðu API-lykilinn og hvort hann tilheyri Azure OpenAI-tilfanginu í reitnum Grunnslóð.', Locked = true, Comment = '%1 = HTTP status';
        BaseUrlTok: Label 'https://x226.test.local', Locked = true;
        BlockedEnuTok: Label 'Ask an administrator to enable Allow HttpClient Requests for Bifrost Language Models in Extension Management, then retry.', Locked = true;
        BlockedIslTok: Label 'Biddu kerfisstjóra um að virkja Leyfa HttpClient-beiðnir fyrir Bifröst mállíkön í viðbótastjórnun og reyndu síðan aftur.', Locked = true;
        CreditBodyTok: Label '{"error":{"code":"insufficient_quota","message":"You exceeded your current quota, key x226-dummy-fixture."}}', Locked = true;
        CreditEnuTok: Label 'The provider answered with HTTP status 429. The Azure OpenAI account has no available credit for the configured model. A Business Central administrator should check billing for this provider account, then try again.', Locked = true;
        CreditIslTok: Label 'Veitandinn svaraði með HTTP-stöðu 429. Reikningurinn hjá Azure OpenAI á enga inneign fyrir stillta mállíkanið. Kerfisstjóri í Business Central ætti að athuga greiðslur og inneign á reikningi veitandans og reyna síðan aftur.', Locked = true;
        DefaultChatUrlTok: Label 'https://x226.test.local/openai/deployments/x226-deployment/chat/completions?api-version=2024-12-01-preview', Locked = true;
        DeploymentTok: Label 'x226-deployment', Locked = true;
        FixtureKeyTok: Label 'x226-dummy-fixture', Locked = true;
        FullPathTok: Label '/openai/deployments/x226-other/chat/completions?api-version=2024-10-21', Locked = true;
        LimitedBodyTok: Label '{"error":{"code":"429","message":"Requests have exceeded the call rate limit, key x226-dummy-fixture."}}', Locked = true;
        LimitedEnuTok: Label 'The provider answered with HTTP status 429. The rate limit or quota is reached. Wait and try again, or check the limits of the deployment.', Locked = true;
        LimitedIslTok: Label 'Veitandinn svaraði með HTTP-stöðu 429. Hraðatakmörkun eða kvóta er náð. Bíddu og reyndu aftur, eða athugaðu takmarkanir uppsetningarinnar.', Locked = true;
        NoAnswerEnuTok: Label 'The provider did not answer. Check Base URL, the network and Timeout Seconds.', Locked = true;
        NoAnswerIslTok: Label 'Veitandinn svaraði ekki. Athugaðu reitinn Grunnslóð, netið og reitinn Tímamörk (sekúndur).', Locked = true;
        NoBaseUrlEnuTok: Label 'No Base URL configured for this language model. Set the Azure OpenAI endpoint URL.', Locked = true;
        NoBaseUrlIslTok: Label 'Engin grunnslóð stillt fyrir þetta mállíkan. Stilltu Azure OpenAI-endapunktsslóðina.', Locked = true;
        NoKeyEnuTok: Label 'No API key configured. Enter a personal or shared API key.', Locked = true;
        NoKeyIslTok: Label 'Enginn API-lykill stilltur. Sláðu inn persónulegan eða sameiginlegan API-lykil.', Locked = true;
        NoModelEnuTok: Label 'No model configured for this language model. Enter the name of the deployment in Model.', Locked = true;
        NoModelIslTok: Label 'Ekkert líkan stillt fyrir þetta mállíkan. Sláðu inn heiti uppsetningarinnar í reitinn Líkan.', Locked = true;
        NotFoundBodyTok: Label '{"error":{"code":"DeploymentNotFound","message":"The API deployment for this resource does not exist. x226-dummy-fixture"}}', Locked = true;
        NotFoundEnuTok: Label 'The provider answered with HTTP status 404. Check Base URL, the name of the deployment in Model, and Chat Path.', Locked = true;
        NotFoundIslTok: Label 'Veitandinn svaraði með HTTP-stöðu 404. Athugaðu reitinn Grunnslóð, heiti uppsetningarinnar í reitnum Líkan og reitinn Spjallslóð.', Locked = true;
        PayloadTok: Label '{"messages":[{"role":"user","content":"hello"}]}', Locked = true;
        ReasonBodyTok: Label '{"error":{"code":"unsupported_parameter","message":"Unsupported parameter x226-dummy-fixture"}}', Locked = true;
        ReplyTok: Label '{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"done"}}],"usage":{"prompt_tokens":7,"completion_tokens":3}}', Locked = true;
        ResponsesPathTok: Label '/openai/responses?api-version=2025-04-01-preview', Locked = true;
        ResponsesReplyTok: Label '{"error":null,"output":[{"type":"message","content":[{"type":"output_text","text":"done"}]}]}', Locked = true;
        SetupEnuTok: Label 'Check the Base URL, model and API key setup on the Bifrost Language Model card; use Bifrost App Secrets to set the API key, then try Test Connection.', Locked = true;
        SetupIslTok: Label 'Athugaðu grunnslóð, líkan og uppsetningu API-lykils á spjaldi Bifröst mállíkans. Stilltu API-lykilinn í leyndarmálum forrita Bifröst og veldu síðan Prófa tengingu.', Locked = true;
        TemplatePathTok: Label '/custom/%1/chat/completions?api-version=%2', Locked = true, Comment = '%1 = deployment, %2 = API version';

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure Card_CorrectSetup_PassesWithOneRequest()
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 65 HTTP Mock";
        Card: TestPage "Bifrost LangModel Card ori";
        LanguageId: Integer;
        OriginalLanguage: Integer;
    begin
        // [SCENARIO AC1, AC4] The card action passes in both languages after one request to the deployment.
        CreateModel(Model, '');
        OriginalLanguage := GlobalLanguage();
        foreach LanguageId in TestLanguages() do begin
            Mock.Configure(200, ReplyTok, false, false);
            ShownMessage := '';
            GlobalLanguage(LanguageId);
            BindSubscription(Mock);
            Card.OpenEdit();
            Card.GoToRecord(Model);
            Card.TestConnection.Invoke();
            Card.Close();
            UnbindSubscription(Mock);
            Assert.AreEqual(ByLanguage(LanguageId, 'Connection test passed.', 'Tengipróf tókst.'), ShownMessage, 'Test Connection result.');
            Assert.AreEqual(1, Mock.GetCallCount(), 'One request.');
            Assert.AreEqual(DefaultChatUrlTok, Mock.GetRequestUrl(), 'Address of the deployment.');
        end;
        GlobalLanguage(OriginalLanguage);
        DeleteModel(Model);
    end;

    [Test]
    procedure Request_EveryAddress_IsTheAddressOfAPrompt()
    var
        ExpectedTemplateUrl: Text;
    begin
        // [SCENARIO AC1] The test calls the same URL as a prompt for every form of the address.
        ExpectedTemplateUrl := BaseUrlTok + '/custom/x226-deployment/chat/completions?api-version=2024-12-01-preview';
        VerifySameUrl(BaseUrlTok, '', ReplyTok, DefaultChatUrlTok);
        VerifySameUrl(BaseUrlTok, TemplatePathTok, ReplyTok, ExpectedTemplateUrl);
        VerifySameUrl(BaseUrlTok, FullPathTok, ReplyTok, BaseUrlTok + FullPathTok);
        VerifySameUrl(BaseUrlTok, ResponsesPathTok, ResponsesReplyTok, BaseUrlTok + ResponsesPathTok);
        VerifySameUrl(BaseUrlTok + '/openai/v1/responses', '', ResponsesReplyTok, BaseUrlTok + '/openai/v1/responses');
    end;

    [Test]
    procedure Request_Body_HoldsOneMessageAndTheLimitOfAChat()
    begin
        // [SCENARIO AC1] The body is model, one user message and the limit; nothing else is sent.
        VerifyBody('', ReplyTok, 'messages', 'max_completion_tokens', 0, 16384);
        VerifyBody('', ReplyTok, 'messages', 'max_completion_tokens', 2500, 2500);
        VerifyBody(ResponsesPathTok, ResponsesReplyTok, 'input', 'max_output_tokens', 0, 16384);
        VerifyBody(ResponsesPathTok, ResponsesReplyTok, 'input', 'max_output_tokens', 2500, 2500);
    end;

    [Test]
    procedure Failure_StatusCodes_SayWhatToCheck()
    begin
        // [SCENARIO AC2] Each status says what to check in both languages. The bodies hold the key, which must not be shown or logged.
        VerifyFailure(401, AccessBodyTok, false, StrSubstNo(AccessEnuTok, 401), StrSubstNo(AccessIslTok, 401));
        VerifyFailure(403, AccessBodyTok, false, StrSubstNo(AccessEnuTok, 403), StrSubstNo(AccessIslTok, 403));
        VerifyFailure(404, NotFoundBodyTok, false, NotFoundEnuTok, NotFoundIslTok);
        VerifyFailure(429, LimitedBodyTok, false, LimitedEnuTok, LimitedIslTok);
        VerifyFailure(429, CreditBodyTok, false, CreditEnuTok, CreditIslTok);
    end;

    [Test]
    procedure Failure_EmptyOrOtherBody_StillSaysWhatToCheck()
    begin
        // [SCENARIO AC2] The fixed text does not need a JSON body.
        VerifyFailure(401, '', false, StrSubstNo(AccessEnuTok, 401), StrSubstNo(AccessIslTok, 401));
        VerifyFailure(404, '<html>x226-dummy-fixture</html>', false, NotFoundEnuTok, NotFoundIslTok);
        VerifyFailure(429, '', false, LimitedEnuTok, LimitedIslTok);
        VerifyFailure(500, '', false, StatusText(500, '', SetupEnuTok, 1033), StatusText(500, '', SetupIslTok, 1039));
    end;

    [Test]
    procedure Failure_NoAnswerOrBlocked_SaysWhatToCheck()
    begin
        // [SCENARIO AC2] No HTTP response, and calls that are blocked for the app.
        VerifyFailure(0, '', false, NoAnswerEnuTok, NoAnswerIslTok);
        VerifyFailure(0, '', true, BlockedEnuTok, BlockedIslTok);
    end;

    [Test]
    procedure Failure_TransportError_IsNoAnswer()
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
    begin
        // [SCENARIO AC2] An error raised by the transport is no answer, and its text is not shown.
        CreateModel(Model, '');
        Mock.Configure(0, '', false, true);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.IsFalse(TempArgument."Result Boolean", 'The test fails.');
        Assert.AreEqual(NoAnswerEnuTok, TempArgument.GetErrorMessage(), 'Text for no answer.');
        DeleteModel(Model);
    end;

    [Test]
    procedure Failure_OtherStatus_ShowsRedactedReason()
    begin
        // [SCENARIO AC2] Another status shows the status, the redacted reason and the general setup text.
        VerifyFailure(400, ReasonBodyTok, false,
            StatusText(400, 'unsupported parameter [redacted]', SetupEnuTok, 1033), StatusText(400, 'unsupported parameter [redacted]', SetupIslTok, 1039));
    end;

    [Test]
    procedure Failure_SuccessStatusWithoutAnswer_Fails()
    begin
        // [SCENARIO AC1] A 2xx answer passes only with a JSON object and no error.
        VerifyFailure(200, '<html>x226-dummy-fixture</html>', false, StatusText(200, '', SetupEnuTok, 1033), StatusText(200, '', SetupIslTok, 1039));
        VerifyFailure(200, '', false, StatusText(200, '', SetupEnuTok, 1033), StatusText(200, '', SetupIslTok, 1039));
        VerifyFailure(200, ReasonBodyTok, false, StatusText(200, '', SetupEnuTok, 1033), StatusText(200, '', SetupIslTok, 1039));
    end;

    [Test]
    procedure Card_FailedTest_ShowsTheText()
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 65 HTTP Mock";
        Card: TestPage "Bifrost LangModel Card ori";
        LanguageId: Integer;
        OriginalLanguage: Integer;
    begin
        // [SCENARIO AC2, AC4] The user sees the text on the card in both languages.
        CreateModel(Model, '');
        Commit(); // asserterror rolls back to here, so the model stays.
        OriginalLanguage := GlobalLanguage();
        foreach LanguageId in TestLanguages() do begin
            Mock.Configure(404, NotFoundBodyTok, false, false);
            GlobalLanguage(LanguageId);
            BindSubscription(Mock);
            Card.OpenEdit();
            Card.GoToRecord(Model);
            asserterror Card.TestConnection.Invoke();
            UnbindSubscription(Mock);
            Assert.AreEqual(ByLanguage(LanguageId, 'Connection test failed. ' + NotFoundEnuTok, 'Tengipróf mistókst. ' + NotFoundIslTok), GetLastErrorText(), 'Error on the card.');
            Assert.AreEqual(1, Mock.GetCallCount(), 'One request and no retry.');
            Card.Close();
        end;
        GlobalLanguage(OriginalLanguage);
        DeleteModel(Model);
    end;

    [Test]
    procedure MissingSetup_SendsNoRequest()
    var
        Model: Record "Bifrost Language Model ori";
    begin
        // [SCENARIO AC3] Key, Base URL and Model are checked in that order, before any request.
        CreateModel(Model, '');
        DeleteKey(Model);
        VerifyNoRequest(Model, '', '', '', NoKeyEnuTok, NoKeyIslTok);
        SetKey(Model);
        VerifyNoRequest(Model, '', '', '', NoBaseUrlEnuTok, NoBaseUrlIslTok);
        VerifyNoRequest(Model, BaseUrlTok, '', '', NoModelEnuTok, NoModelIslTok);
        VerifyNoRequest(Model, BaseUrlTok, TemplatePathTok, '', NoModelEnuTok, NoModelIslTok);
        VerifyNoRequest(Model, BaseUrlTok, ResponsesPathTok, '', NoModelEnuTok, NoModelIslTok);
        VerifyNoRequest(Model, BaseUrlTok + '/openai/v1/responses', '', '', NoModelEnuTok, NoModelIslTok);
        DeleteModel(Model);
    end;

    [Test]
    procedure EmptyModel_FullPath_IsSent()
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
    begin
        // [SCENARIO AC3] A full path already names the deployment, so an empty Model is not refused.
        CreateModel(Model, FullPathTok);
        Model.Model := '';
        Model.Modify();
        Mock.Configure(200, ReplyTok, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.IsTrue(TempArgument."Result Boolean", TempArgument.GetErrorMessage());
        Assert.AreEqual(1, Mock.GetCallCount(), 'One request.');
        Assert.AreEqual(BaseUrlTok + FullPathTok, Mock.GetRequestUrl(), 'Stored path.');
        DeleteModel(Model);
    end;

    [Test]
    procedure UsageLog_TestIsNotCounted_NextPromptIs()
    begin
        // [SCENARIO AC4] No usage row for the test, and nothing is left behind that a later prompt would save.
        VerifyUsage(true, 1);
        VerifyUsage(false, 0);
    end;

    [Test]
    procedure RequestDebugMode_KeyIsNotLogged()
    var
        Setup: Record "Setup ori";
        OriginalDebugMode: Boolean;
    begin
        // [SCENARIO AC2] The Request Log holds no key and no body with request debug mode on.
        OriginalDebugMode := Setup.GetRequestDebugMode();
        SetDebugMode(true);
        Assert.IsTrue(Setup.GetRequestDebugMode(), 'Request debug mode is on.');
        VerifyFailure(401, AccessBodyTok, false, StrSubstNo(AccessEnuTok, 401), StrSubstNo(AccessIslTok, 401));
        VerifyFailure(404, NotFoundBodyTok, false, NotFoundEnuTok, NotFoundIslTok);
        VerifyFailure(429, LimitedBodyTok, false, LimitedEnuTok, LimitedIslTok);
        VerifyFailure(400, ReasonBodyTok, false,
            StatusText(400, 'unsupported parameter [redacted]', SetupEnuTok, 1033), StatusText(400, 'unsupported parameter [redacted]', SetupIslTok, 1039));
        SetDebugMode(OriginalDebugMode);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    [HandlerFunctions('MessageHandler')]
    procedure Permissions_LanguageModelRole_CanTest()
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        Mock: Codeunit "LLM 65 HTTP Mock";
        Card: TestPage "Bifrost LangModel Card ori";
    begin
        // [SCENARIO AC1, AC2] A user with the BIFROST LLM permission set gets the same result and the same text.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST LLM ori');
        CreateModel(Model, '');
        Mock.Configure(200, ReplyTok, false, false);
        BindSubscription(Mock);
        Card.OpenEdit();
        Card.GoToRecord(Model);
        Card.TestConnection.Invoke();
        Card.Close();
        UnbindSubscription(Mock);
        Assert.AreEqual(1, Mock.GetCallCount(), 'One request.');
        Assert.AreNotEqual('', ShownMessage, 'The card says that the test passed.');

        Mock.Configure(401, AccessBodyTok, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.AreEqual(StrSubstNo(AccessEnuTok, 401), TempArgument.GetErrorMessage(), 'Text for a refused key.');
    end;

    local procedure VerifySameUrl(BaseUrl: Text; ChatPath: Text; ProviderReply: Text; ExpectedUrl: Text)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
    begin
        CreateModel(Model, ChatPath);
        Model."Base URL" := CopyStr(BaseUrl, 1, MaxStrLen(Model."Base URL"));
        Model.Modify();
        Mock.Configure(200, ProviderReply, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.IsTrue(TempArgument."Result Boolean", TempArgument.GetErrorMessage());
        Assert.AreEqual('', TempArgument.GetErrorMessage(), 'No error text.');
        Assert.AreEqual(1, Mock.GetCallCount(), 'One request.');
        Assert.AreEqual(ExpectedUrl, Mock.GetRequestUrl(), 'Address of the test.');

        Mock.Configure(200, ProviderReply, false, false);
        RunPrompt(Model, Mock);
        Assert.AreEqual(ExpectedUrl, Mock.GetRequestUrl(), 'Address of a prompt.');
        DeleteModel(Model);
    end;

    local procedure VerifyBody(ChatPath: Text; ProviderReply: Text; MessagesKey: Text; LimitKey: Text; MaxTokens: Integer; ExpectedLimit: Integer)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
        Body: JsonObject;
        Message: JsonObject;
    begin
        CreateModel(Model, ChatPath);
        Model."Max Tokens" := MaxTokens;
        Model.Modify();
        Mock.Configure(200, ProviderReply, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Body.ReadFrom(Mock.GetRequestBody());
        Assert.AreEqual(3, Body.Keys().Count(), 'Only model, message and limit: ' + Mock.GetRequestBody());
        Assert.AreEqual(DeploymentTok, Body.GetText('model'), 'Model.');
        Assert.AreEqual(ExpectedLimit, Body.GetInteger(LimitKey), 'Limit of a chat.');
        Assert.AreEqual(1, Body.GetArray(MessagesKey).Count(), 'One message.');
        Message := Body.GetArray(MessagesKey).GetObject(0);
        Assert.AreEqual('user', Message.GetText('role'), 'User message.');
        DeleteModel(Model);
    end;

    local procedure VerifyFailure(Status: Integer; ProviderBody: Text; Blocked: Boolean; EnglishText: Text; IcelandicText: Text)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
        LanguageId: Integer;
        LastEntryNo: BigInteger;
    begin
        CreateModel(Model, '');
        SetRecording(true);
        foreach LanguageId in TestLanguages() do begin
            LastEntryNo := LastRequestLogEntryNo();
            Mock.Configure(Status, ProviderBody, Blocked, false);
            RunTest(Model, Mock, TempArgument, LanguageId);
            Assert.IsFalse(TempArgument."Result Boolean", StrSubstNo('Status %1 fails.', Status));
            Assert.AreEqual(ByLanguage(LanguageId, EnglishText, IcelandicText), TempArgument.GetErrorMessage(), StrSubstNo('Text for status %1.', Status));
            Assert.AreEqual(1, Mock.GetCallCount(), 'One request and no retry.');
            Assert.IsFalse(TempArgument.GetErrorMessage().Contains(FixtureKeyTok), 'The key is not shown.');
            VerifyRequestLog(LastEntryNo);
            Assert.AreEqual(0, UsageRows(Model), 'No usage row.');
        end;
        DeleteModel(Model);
    end;

    local procedure VerifyRequestLog(LastEntryNo: BigInteger)
    var
        RequestLog: Record "Request Log ori";
        Reader: Codeunit "Request Log Reader ori";
        TempBlob: Codeunit "Temp Blob";
        RowRef: RecordRef;
        Index: Integer;
    begin
        RequestLog.SetFilter("Entry No.", '>%1', LastEntryNo);
        Assert.AreEqual(1, RequestLog.Count(), 'One Request Log row for the round.');
        RequestLog.FindFirst();
        RowRef.GetTable(RequestLog);
        for Index := 1 to RowRef.FieldCount() do
            if RowRef.FieldIndex(Index).Type = FieldType::Blob then begin
                Clear(TempBlob);
                TempBlob.FromRecordRef(RowRef, RowRef.FieldIndex(Index).Number);
                Assert.IsFalse(TempBlob.HasValue(), 'No body is kept in Request Log field ' + RowRef.FieldIndex(Index).Name);
            end else
                Assert.IsFalse(Format(RowRef.FieldIndex(Index).Value).Contains(FixtureKeyTok), 'Key in Request Log field ' + RowRef.FieldIndex(Index).Name);
        Assert.AreEqual('', Reader.GetRequestBody(RequestLog."Entry No."), 'No request body is kept.');
    end;

    local procedure VerifyNoRequest(var Model: Record "Bifrost Language Model ori"; BaseUrl: Text; ChatPath: Text; ModelName: Text; EnglishText: Text; IcelandicText: Text)
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
        LanguageId: Integer;
        LastEntryNo: BigInteger;
    begin
        Model."Base URL" := CopyStr(BaseUrl, 1, MaxStrLen(Model."Base URL"));
        Model."Chat Path" := CopyStr(ChatPath, 1, MaxStrLen(Model."Chat Path"));
        Model.Model := CopyStr(ModelName, 1, MaxStrLen(Model.Model));
        Model.Modify();
        LastEntryNo := LastRequestLogEntryNo();
        foreach LanguageId in TestLanguages() do begin
            Mock.Configure(200, ReplyTok, false, false);
            RunTest(Model, Mock, TempArgument, LanguageId);
            Assert.IsFalse(TempArgument."Result Boolean", 'The test fails.');
            Assert.AreEqual(ByLanguage(LanguageId, EnglishText, IcelandicText), TempArgument.GetErrorMessage(), 'Text for the missing value.');
            Assert.AreEqual(0, Mock.GetCallCount(), 'No request.');
        end;
        Assert.AreEqual(LastEntryNo, LastRequestLogEntryNo(), 'Nothing is written to the Request Log.');
    end;

    local procedure VerifyUsage(Recording: Boolean; ExpectedPromptRows: Integer)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Mock: Codeunit "LLM 65 HTTP Mock";
    begin
        SetRecording(Recording);
        CreateModel(Model, '');
        // A first prompt leaves the usage context of this model in the session, which a counted test would reuse.
        Mock.Configure(200, ReplyTok, false, false);
        RunPrompt(Model, Mock);
        Assert.AreEqual(ExpectedPromptRows, UsageRows(Model), 'A prompt is counted when recording is on.');

        Mock.Configure(200, ReplyTok, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.IsTrue(TempArgument."Result Boolean", TempArgument.GetErrorMessage());
        Mock.Configure(401, AccessBodyTok, false, false);
        RunTest(Model, Mock, TempArgument, 1033);
        Assert.IsFalse(TempArgument."Result Boolean", 'The test fails.');
        Assert.AreEqual(ExpectedPromptRows, UsageRows(Model), 'The tests are not counted.');

        Mock.Configure(200, ReplyTok, false, false);
        RunPrompt(Model, Mock);
        Assert.AreEqual(2 * ExpectedPromptRows, UsageRows(Model), 'The next prompt saves only itself.');
        DeleteModel(Model);
    end;

    local procedure RunTest(var Model: Record "Bifrost Language Model ori"; var Mock: Codeunit "LLM 65 HTTP Mock"; var TempArgument: Record "Bifrost Chat Argument ori" temporary; LanguageId: Integer)
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        OriginalLanguage: Integer;
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        Clear(TempArgument);
        ProviderBase.BuildModelChatArgument(Model, TempArgument);
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::TestConnection;
        Provider := Model."Chat Provider";
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        BindSubscription(Mock);
        Provider.Execute(TempArgument);
        UnbindSubscription(Mock);
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure RunPrompt(var Model: Record "Bifrost Language Model ori"; var Mock: Codeunit "LLM 65 HTTP Mock")
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        ProviderBase.BuildModelChatArgument(Model, TempArgument);
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::CompletePrompt;
        TempArgument.SetPayload(PayloadTok);
        Provider := Model."Chat Provider";
        BindSubscription(Mock);
        Provider.Execute(TempArgument);
        UnbindSubscription(Mock);
        Assert.IsTrue(TempArgument.GetResultText().Contains('"done"'), 'The prompt is answered: ' + TempArgument.GetResultText());
    end;

    local procedure StatusText(Status: Integer; Reason: Text; WhatToCheck: Text; LanguageId: Integer): Text
    begin
        if Reason <> '' then
            Reason := ByLanguage(LanguageId, ' Provider reason: ', ' Ástæða veitanda: ') + Reason + '.';
        exit(ByLanguage(LanguageId, 'The provider answered with HTTP status ', 'Veitandinn svaraði með HTTP-stöðu ') + Format(Status, 0, 9) + '.' + Reason + ' ' + WhatToCheck);
    end;

    local procedure UsageRows(Model: Record "Bifrost Language Model ori"): Integer
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        UsageLog.SetRange("Language Model Code", Model.Code);
        exit(UsageLog.Count());
    end;

    local procedure LastRequestLogEntryNo(): BigInteger
    var
        RequestLog: Record "Request Log ori";
    begin
        if RequestLog.FindLast() then
            exit(RequestLog."Entry No.");
    end;

    local procedure SetRecording(Recording: Boolean)
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        UsageSetup.EnsureDefault();
        UsageSetup.Get();
        UsageSetup."Record Usage" := Recording;
        UsageSetup.Modify();
    end;

    local procedure SetDebugMode(DebugMode: Boolean)
    var
        SetupPage: TestPage "Setup ori";
    begin
        SetupPage.OpenEdit();
        SetupPage."Request Debug Mode".SetValue(DebugMode);
        SetupPage.Close();
    end;

    local procedure CreateModel(var Model: Record "Bifrost Language Model ori"; ChatPath: Text)
    begin
        Clear(Model);
        Model.Init();
        Model.Code := CopyStr('X226' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(Model.Code));
        Model.Validate("Chat Provider", Model."Chat Provider"::"Azure OpenAI");
        Model."Base URL" := BaseUrlTok;
        Model.Model := DeploymentTok;
        Model."Chat Path" := CopyStr(ChatPath, 1, MaxStrLen(Model."Chat Path"));
        Model."Max Tokens" := 0;
        Model.Insert(true);
        SetKey(Model);
    end;

    local procedure SetKey(Model: Record "Bifrost Language Model ori")
    var
        Secrets: Codeunit "LangModel Secrets ori";
        FixtureKey: SecretText;
    begin
        FixtureKey := Format(FixtureKeyTok);
        Secrets.SetUserKey(Model.Code, FixtureKey);
    end;

    local procedure DeleteKey(Model: Record "Bifrost Language Model ori")
    var
        Secrets: Codeunit "LangModel Secrets ori";
    begin
        Secrets.ClearUserKey(Model.Code);
    end;

    local procedure DeleteModel(var Model: Record "Bifrost Language Model ori")
    begin
        DeleteKey(Model);
        Model.Delete(true);
    end;

    local procedure TestLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure ByLanguage(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        ShownMessage := Message;
    end;
}
