namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Story #215: provider account failures (credit, rate limit, access) are classified before redaction and answered with a
/// clear coded error. providerReason carries the class; the top-level code is an existing enum value. HTTP mock only.
/// </summary>
codeunit 96181 "LLM 215 Account Err Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        MarkerTok: Label 'Z9Q7-oinn215', Locked = true;
        BillingEnTok: Label 'billing', Locked = true;
        BillingIsTok: Label 'greiðslur og inneign', Locked = true;
        ConfiguredModelEnTok: Label 'the configured model', Locked = true;
        ConfiguredModelIsTok: Label 'stillta mállíkanið', Locked = true;
        AnthropicCreditBodyTok: Label '{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API. Z9Q7-oinn215 sk-ant-secret https://x.example/acct_123"}}', Locked = true;

    [Test]
    procedure Anthropic400CreditMessage_ReturnsAccountCredit()
    var
        Response: JsonObject;
    begin
        // Story #215 AC1 | Time: none | Risk: a billing failure is shown as a generic request error.
        Response := RunAskFailure(400, AnthropicCreditBodyTok);
        AssertClass(Response, 'PreconditionFailed', 'ProviderAccountCredit');
        Assert.IsTrue(Response.GetText('error').Contains('Anthropic'), 'The message names the provider.');
        Assert.IsTrue(Response.GetText('error').Contains(Localized(BillingEnTok, BillingIsTok)), 'The message says what to do: ' + Response.GetText('error'));
        AssertNoRawText(Response);
    end;

    [Test]
    procedure OpenAI429CreditCode_ReturnsAccountCredit()
    var
        Response: JsonObject;
    begin
        // Story #215 AC2 | Time: none | Risk: out-of-credit 429 is reported as a retryable rate limit.
        Response := RunPrompt(429, '{"error":{"message":"You exceeded your current quota Z9Q7-oinn215","type":"insufficient_quota","code":"credit_balance_exhausted"}}');
        AssertClass(Response, 'PreconditionFailed', 'ProviderAccountCredit');
        Assert.AreEqual('429 credit_balance_exhausted', Response.GetText('received'), 'Status and allowlisted code.');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure OpenAI429InsufficientQuota_ReturnsAccountCredit()
    var
        Response: JsonObject;
    begin
        // Story #215 AC2 | Time: none | Risk: insufficient_quota not recognised.
        Response := RunPrompt(429, '{"error":{"message":"Z9Q7-oinn215","type":"insufficient_quota","code":"insufficient_quota"}}');
        AssertClass(Response, 'PreconditionFailed', 'ProviderAccountCredit');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure OpenAI429WithoutBillingSignal_ReturnsRateLimited()
    var
        Response: JsonObject;
    begin
        // Story #215 AC2 | Time: none | Risk: a plain 429 is classed as credit.
        Response := RunPrompt(429, '{"error":{"message":"Rate limit reached Z9Q7-oinn215","type":"requests","code":"rate_limit_exceeded"}}');
        AssertClass(Response, 'Retryable', 'ProviderRateLimited');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure Status429EmptyBody_ReturnsRateLimited()
    var
        Response: JsonObject;
    begin
        // Story #215 AC2 | Time: none | Risk: empty or non-JSON 429 body (boundary).
        Response := RunPrompt(429, 'plain text Z9Q7-oinn215');
        AssertClass(Response, 'Retryable', 'ProviderRateLimited');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure Status401And403_ReturnAccessDenied()
    var
        Response: JsonObject;
    begin
        // Story #215 AC3 | Time: none | Risk: authentication failures stay generic.
        Response := RunPrompt(401, '{"error":{"message":"Incorrect API key Z9Q7-oinn215","type":"invalid_request_error","code":"invalid_api_key"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        AssertNoRawText(Response);
        Response := RunPrompt(403, '{"error":{"code":403,"message":"Z9Q7-oinn215","status":"PERMISSION_DENIED"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure Status400ModelNotAvailable_ReturnsAccessDenied()
    var
        Response: JsonObject;
    begin
        // Story #215 AC3 | Time: none | Risk: model not available to the account looks like a request error.
        Response := RunPrompt(400, '{"error":{"message":"The project does not have access to model gpt-9 Z9Q7-oinn215","type":"invalid_request_error"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure BillingCodeWins_OverStatusAndMessage()
    var
        Response: JsonObject;
    begin
        // Story #215 ruling 2 | Time: none | Risk: signal order. 403 stays access; a billing code on a 400 is credit.
        Response := RunPrompt(400, '{"error":{"message":"anything","code":"insufficient_quota"}}');
        AssertClass(Response, 'PreconditionFailed', 'ProviderAccountCredit');
        Response := RunPrompt(403, '{"error":{"message":"credit balance is too low","code":"insufficient_quota"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
    end;

    [Test]
    procedure OtherErrors_BehaveAsBefore()
    var
        Response: JsonObject;
    begin
        // Story #215 AC3 | Time: none | Risk: ordinary failures change.
        Response := RunPrompt(400, '{"error":{"message":"invalid model Z9Q7-oinn215","type":"invalid_request_error"}}');
        Assert.AreEqual('PreconditionFailed', Response.GetText('code'), 'Generic refusal keeps its code.');
        Assert.IsFalse(Response.Contains('providerReason'), 'No class on an ordinary 400.');
        Assert.IsTrue(Response.GetText('error').Contains('invalid model [redacted]'), 'Redacted reason kept: ' + Response.GetText('error'));
        Response := RunPrompt(500, '{"error":{"message":"boom"}}');
        Assert.AreEqual('Retryable', Response.GetText('code'), '5xx stays retryable.');
        Assert.IsFalse(Response.Contains('providerReason'), 'No class on a 5xx.');
    end;

    [Test]
    procedure UnknownCodeAndUnsafeModel_UseSafeFallbacks()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Response: JsonObject;
        Failure: JsonObject;
    begin
        // Story #215 ruling 5 | Time: none | Risk: provider-chosen code or label echoed.
        Failure := ProviderBase.BuildPromptError(429, false, 'acct_secret_value', 'ProviderAccountCredit');
        Assert.IsFalse(Failure.Contains('providerErrorCode'), 'A code outside the allowlist is dropped.');
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert(true);
        ProviderBase.RespondPromptError(TempArgument, Failure, 'OpenAI', 'bad model <script>' + MarkerTok);
        Response.ReadFrom(TempArgument.GetResponseText());
        Assert.IsTrue(Response.GetText('error').Contains(Localized(ConfiguredModelEnTok, ConfiguredModelIsTok)), 'Unsafe model label replaced: ' + Response.GetText('error'));
        AssertNoRawText(Response);
        TempArgument.Delete();
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert(true);
        ProviderBase.RespondPromptError(TempArgument, Failure, 'OpenAI', 'gpt-4o');
        Response.ReadFrom(TempArgument.GetResponseText());
        Assert.IsTrue(Response.GetText('error').Contains('gpt-4o'), 'A safe model literal is named.');
    end;

    [Test]
    procedure UnknownPlainModelNames_AreNotEchoed()
    var
        Response: JsonObject;
        ModelName: Text;
    begin
        // Story #215 ruling 5 | Time: none | Risk: an account id or key typed into the Model field is reflected.
        foreach ModelName in PlainUnknownModelNames() do begin
            Response := Answer(BuildRateFailure(), 'OpenAI', ModelName);
            Assert.IsFalse(Response.GetText('error').Contains(ModelName), 'Not echoed: ' + Response.GetText('error'));
            Assert.IsTrue(Response.GetText('error').Contains(Localized(ConfiguredModelEnTok, ConfiguredModelIsTok)), 'Fallback used: ' + Response.GetText('error'));
        end;
        Response := Answer(BuildRateFailure(), 'acct_123', 'gpt-4o');
        Assert.IsFalse(Response.GetText('error').Contains('acct_123'), 'An unregistered provider name is not echoed.');
    end;

    [Test]
    procedure RequestLogReason_IsClassNotProviderText()
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        CallLog: Codeunit "LLM Call Log ori";
        ErrorCode: Text;
        Reason: Text;
    begin
        // Story #215 AC4 | Time: none | Risk: the log keeps the raw billing message.
        Reason := ProviderBase.ReadProviderFailure(400, AnthropicCreditBodyTok, ErrorCode);
        Assert.AreEqual('ProviderAccountCredit', Reason, 'The class is stored.');
        Assert.AreEqual('invalid_request_error', ErrorCode, 'The allowlisted generic provider type is kept.');
        Assert.AreEqual('HTTP_400 invalid_request_error: ProviderAccountCredit', CallLog.ErrorDetail(400, ErrorCode, Reason), 'Log detail has class only.');
        Reason := ProviderBase.ReadProviderFailure(429, '{"error":{"code":"insufficient_quota","message":"Z9Q7-oinn215"}}', ErrorCode);
        Assert.AreEqual('insufficient_quota', ErrorCode, 'The allowlisted provider code is stored.');
        Assert.IsFalse(CallLog.ErrorDetail(429, ErrorCode, Reason).Contains(MarkerTok), 'No raw text in the log detail.');
    end;

    [Test]
    procedure AccessMessageOnNon400_ReturnsAccessDenied()
    var
        Response: JsonObject;
    begin
        // Story #215 ruling 2 | Time: none | Risk: the denial message is only read on 400.
        Response := RunPrompt(404, '{"error":{"code":"model_not_found","message":"You do not have access to model gpt-4o Z9Q7-oinn215"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        AssertNoRawText(Response);
        Response := RunPrompt(429, '{"error":{"type":"invalid_request_error","message":"This model is not available to your account Z9Q7-oinn215"}}');
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        AssertNoRawText(Response);
    end;

    [Test]
    procedure ProviderCaptionsWithParentheses_AreNamed()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Response: JsonObject;
        ProviderName: Text;
        Provider: Enum "Bifrost LangModel Prov. ori";
    begin
        // Story #215 ruling 5 | Time: none | Risk: Gemini and xAI are answered as "language model provider".
        foreach Provider in ParenthesisedProviders() do begin
            ProviderName := Format(Provider);
            TempArgument.DeleteAll();
            TempArgument.Init();
            TempArgument.ID := CreateGuid();
            TempArgument.Insert(true);
            ProviderBase.RespondPromptError(TempArgument, ProviderBase.BuildPromptError(429, false), ProviderName, 'test-model');
            Response.ReadFrom(TempArgument.GetResponseText());
            Assert.IsTrue(Response.GetText('error').Contains(ProviderName), 'Provider named: ' + Response.GetText('error'));
        end;
    end;

    [Test]
    procedure AccountClass_IsPersistedInBothLogs()
    var
        UsageLog: Record "LLM Usage Log ori";
        UsageSetup: Record "LLM Usage Setup ori";
        Usage: Codeunit "LLM Usage Recorder ori";
        RowRef: RecordRef;
    begin
        // Story #215 AC4 | Time: none | Risk: the logs show an ordinary invalid request for a billing failure.
        UsageSetup.EnsureDefault();
        UsageSetup.Get();
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Commit();
        Usage.BeginScope();
        RunPrompt(400, AnthropicCreditBodyTok);
        Usage.EndScope();
        UsageLog.FindLast();
        Assert.IsTrue(UsageLog."Error Reason".Contains('ProviderAccountCredit'), 'Usage row: ' + UsageLog."Error Reason");
        Assert.IsFalse(UsageLog."Error Reason".Contains(MarkerTok), 'No provider text in the usage row.');
        RowRef.Open(Database::"Request Log ori");
        RowRef.Field(1).SetRange(UsageLog."Call Request Log Entry No.");
        Assert.IsTrue(RowRef.FindFirst(), 'The call row exists.');
        Assert.IsTrue(Format(RowRef.Field(11).Value).Contains('ProviderAccountCredit'), 'Request Log row: ' + Format(RowRef.Field(11).Value));
        Assert.IsFalse(Format(RowRef.Field(11).Value).Contains(MarkerTok), 'No provider text in the Request Log row.');
    end;

    [Test]
    procedure ContractListsAccountErrors()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        ErrorsText: Text;
        Notes: Text;
    begin
        // Story #215 AC5 | Time: none | Risk: served Notes contradict the account-error contract.
        Assert.IsTrue(ContractMgt.GetContract("Message Type ori"::"LLM.Prompt.Ask", Contract), 'Ask serves its contract.');
        Contract.GetArray('errors').WriteTo(ErrorsText);
        Notes := Contract.GetText('notes');
        Assert.IsTrue(ErrorsText.Contains('ProviderAccountCredit'), 'Credit class listed.');
        Assert.IsTrue(ErrorsText.Contains('ProviderRateLimited'), 'Rate class listed.');
        Assert.IsTrue(ErrorsText.Contains('ProviderAccessDenied'), 'Access class listed.');
        Assert.IsFalse(ErrorsText.ToLower().Contains('force'), 'No text tells callers to retry with force.');
        Assert.IsFalse(ErrorsText.Contains('refused authentication'), 'The superseded 401/403 entry is gone.');
        Assert.IsFalse(ErrorsText.Contains('408, 429'), 'No entry calls every 429 retryable.');
        Assert.IsTrue(Notes.Contains('PreconditionFailed with ProviderAccountCredit'), 'Notes map billing to its code and reason.');
        Assert.IsTrue(Notes.Contains('PermissionDenied with ProviderAccessDenied'), 'Notes map access to its code and reason.');
        Assert.IsTrue(Notes.Contains('Retryable with ProviderRateLimited'), 'Notes map rate limiting to its code and reason.');
        Assert.IsTrue(Notes.Contains('billing, credit or quota must be resolved by an administrator'), 'Notes explain the billing action.');
        Assert.IsTrue(Notes.Contains('authentication failed (HTTP 401/403) or the model is not available to the account'), 'Notes cover authentication and model access.');
        Assert.IsTrue(Notes.Contains('HTTP 429 without a billing or access signal'), 'Notes distinguish retryable 429 from account failures.');
        Assert.IsFalse(Notes.Contains('PreconditionFailed (provider authentication failed'), 'Notes no longer promise the old auth mapping.');
        Assert.IsFalse(Notes.Contains('408, 429'), 'Notes no longer call every 429 retryable.');
    end;

    [Test]
    procedure AccessDeniedIcelandic_NamedModel_WholeSentence()
    begin
        // Story #219 AC1 | Time: none | Risk: the model name follows a verb that takes the wrong case.
        VerifyAccessSentence(1039, 'gpt-4o', 'Reikningurinn hjá OpenAI má ekki nota líkanið gpt-4o.');
    end;

    [Test]
    procedure AccessDeniedIcelandic_BlankModel_WholeSentence()
    begin
        // Story #219 AC1 | Time: none | Risk: the configured-model text is shown in the wrong case.
        VerifyAccessSentence(1039, '', 'Reikningurinn hjá OpenAI má ekki nota stillta mállíkanið.');
    end;

    [Test]
    procedure AccessDeniedEnglish_SentencesUnchanged()
    begin
        // Story #219 AC2 | Time: none | Risk: the Icelandic correction changes the English text.
        VerifyAccessSentence(1033, 'gpt-4o', 'The OpenAI account is not allowed to use model gpt-4o.');
        VerifyAccessSentence(1033, '', 'The OpenAI account is not allowed to use the configured model.');
    end;

    local procedure VerifyAccessSentence(LanguageId: Integer; ModelName: Text; ExpectedSentence: Text)
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Response: JsonObject;
        ErrorText: Text;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Response := Answer(ProviderBase.BuildPromptError(401, false), 'OpenAI', ModelName);
        GlobalLanguage(OriginalLanguage);
        AssertClass(Response, 'PermissionDenied', 'ProviderAccessDenied');
        ErrorText := Response.GetText('error');
        Assert.AreEqual(ExpectedSentence, ErrorText.Substring(1, ErrorText.IndexOf('. ')), 'The whole first sentence.');
    end;

    local procedure ParenthesisedProviders() Providers: List of [Enum "Bifrost LangModel Prov. ori"]
    begin
        Providers.Add(Enum::"Bifrost LangModel Prov. ori"::Google);
        Providers.Add(Enum::"Bifrost LangModel Prov. ori"::"xAI");
    end;

    local procedure PlainUnknownModelNames() Names: List of [Text]
    begin
        Names.Add('acct_123');
        Names.Add('sk-ant-secret');
        Names.Add('my-deployment');
    end;

    local procedure BuildRateFailure(): JsonObject
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        exit(ProviderBase.BuildPromptError(429, false));
    end;

    local procedure Localized(English: Text; Icelandic: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure AssertClass(Response: JsonObject; ExpectedCode: Text; ExpectedClass: Text)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        Assert.AreEqual(ExpectedCode, Response.GetText('code'), ResponseText);
        Assert.AreEqual(ExpectedClass, Response.GetText('providerReason'), ResponseText);
    end;

    local procedure AssertNoRawText(Response: JsonObject)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        Assert.IsFalse(ResponseText.Contains(MarkerTok), 'Provider text stays private: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('sk-ant'), 'No key: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('acct_123'), 'No account id: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('https://'), 'No URL: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('credit balance is too low'), 'No provider wording: ' + ResponseText);
    end;

    local procedure RunPrompt(Status: Integer; Body: Text) Response: JsonObject
    var
        Client: Codeunit "LangModel API Client ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        EmptyKey: SecretText;
        Request: JsonObject;
        Failure: JsonObject;
    begin
        Request.Add('model', 'gpt-4o');
        Mock.ConfigureStatus(Status, Body);
        BindSubscription(Mock);
        Failure := Client.SendPromptToEndpoint('https://example.invalid/prompt', 'Authorization', EmptyKey, 1000, Request);
        UnbindSubscription(Mock);
        Response := Answer(Failure, 'OpenAI', 'gpt-4o');
    end;

    local procedure RunAskFailure(Status: Integer; Body: Text) Response: JsonObject
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AnthropicProxy: Codeunit "Anthropic LangModel Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Failure: JsonObject;
        ReplyText: Text;
        KeyText: Text;
        KeyValue: SecretText;
    begin
        KeyText := 'test-key';
        KeyValue := KeyText;
        TempArgument.Init();
        TempArgument."Base URL" := 'https://mock.test.local';
        TempArgument.Model := 'test-model';
        TempArgument.SetApiKey(KeyValue);
        Mock.ConfigureStatus(Status, Body);
        BindSubscription(Mock);
        ReplyText := AnthropicProxy.SendChatMessage(TempArgument, AskPayload());
        UnbindSubscription(Mock);
        Assert.IsTrue(Failure.ReadFrom(ReplyText), ReplyText);
        Response := Answer(Failure, 'Anthropic', 'claude-test');
    end;

    local procedure Answer(Failure: JsonObject; ProviderName: Text; ModelName: Text) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert(true);
        ProviderBase.RespondPromptError(TempArgument, Failure, ProviderName, ModelName);
        Response.ReadFrom(TempArgument.GetResponseText());
    end;

    local procedure AskPayload() PayloadText: Text
    var
        PayloadObject: JsonObject;
        Messages: JsonArray;
        Message: JsonObject;
    begin
        Message.Add('role', 'user');
        Message.Add('content', 'QUESTION:\nSay hi.');
        Messages.Add(Message);
        PayloadObject.Add('messages', Messages);
        PayloadObject.Add('model', 'test-model');
        PayloadObject.WriteTo(PayloadText);
    end;
}
