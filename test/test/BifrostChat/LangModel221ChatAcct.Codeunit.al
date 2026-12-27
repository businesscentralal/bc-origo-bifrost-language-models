namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.Globalization;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Story #221: the Web Client chat answers a provider account failure (credit, rate limit, access) with the text of
/// LLM.Prompt.* (#215), in the first call and after a tool result. HTTP mock only; no provider is called.
/// </summary>
codeunit 96183 "LangModel 221 Chat Acct"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        MarkerTok: Label 'Z9Q7-oinn221', Locked = true;
        CreditBodyTok: Label '{"error":{"message":"You have no credits Z9Q7-oinn221 sk-ant-secret https://x.example/acct_221","type":"insufficient_quota","code":"insufficient_quota"}}', Locked = true;
        AnthropicCreditBodyTok: Label '{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API. Z9Q7-oinn221 sk-ant-secret https://x.example/acct_221"}}', Locked = true;
        RateBodyTok: Label '{"error":{"message":"Rate limit reached Z9Q7-oinn221 https://x.example/acct_221","type":"rate_limit_error","code":"rate_limit_exceeded"}}', Locked = true;
        AccessBodyTok: Label '{"error":{"message":"Incorrect API key Z9Q7-oinn221 sk-ant-secret","type":"authentication_error","code":"invalid_api_key"}}', Locked = true;
        OtherBodyTok: Label '{"error":{"message":"boom Z9Q7-oinn221","type":"server_error"}}', Locked = true;
        AnthropicToolTok: Label '{"content":[{"type":"tool_use","id":"call221","name":"who_am_i","input":{}}],"stop_reason":"tool_use"}', Locked = true;
        CompletionsToolTok: Label '{"choices":[{"message":{"role":"assistant","content":null,"tool_calls":[{"id":"call221","type":"function","function":{"name":"who_am_i","arguments":"{}"}}]},"finish_reason":"tool_calls"}]}', Locked = true;
        ResponsesToolTok: Label '{"status":"completed","output":[{"type":"function_call","call_id":"call221","name":"who_am_i","arguments":"{}"}]}', Locked = true;
        ToolResultsTok: Label '[{"id":"call221","result":"fixture identity"}]', Locked = true;

    [Test]
    procedure Anthropic_AccountFailures_FirstCall_EnglishAndIcelandic()
    begin
        // Story #221 AC1-AC3 | Time: none | Risk: the chat says only that the prompt could not be completed.
        VerifyAllClasses(Enum::"Bifrost LangModel Prov. ori"::Anthropic, 'claude-sonnet-4-6', AnthropicCreditBodyTok, '');
    end;

    [Test]
    procedure Anthropic_AccountFailures_AfterToolResult_EnglishAndIcelandic()
    begin
        // Story #221 AC1-AC3 | Time: none | Risk: only the first round of a turn gets the account text.
        VerifyAllClasses(Enum::"Bifrost LangModel Prov. ori"::Anthropic, 'claude-sonnet-4-6', AnthropicCreditBodyTok, AnthropicToolTok);
    end;

    [Test]
    procedure Completions_AccountFailures_FirstCall_EnglishAndIcelandic()
    begin
        // Story #221 AC1-AC3 | Time: none | Risk: the provider's English text, link and status reach the chat.
        VerifyAllClasses(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', CreditBodyTok, '');
    end;

    [Test]
    procedure Completions_AccountFailures_AfterToolResult_EnglishAndIcelandic()
    begin
        // Story #221 AC1-AC3 | Time: none | Risk: the provider's text comes back after a tool round.
        VerifyAllClasses(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', CreditBodyTok, CompletionsToolTok);
    end;

    [Test]
    procedure Gemini_And_XAI_CreditFailure_ShowsAccountText()
    begin
        // Story #221 ruling 2 | Time: none | Risk: one provider does not set the account class.
        VerifyFailure(Enum::"Bifrost LangModel Prov. ori"::Google, 'gemini-2.5-flash', 429, CreditBodyTok, '', 1033);
        VerifyFailure(Enum::"Bifrost LangModel Prov. ori"::"xAI", 'grok-4', 429, CreditBodyTok, '', 1033);
    end;

    [Test]
    procedure ResponsesPath_CreditFailure_ShowsAccountText()
    begin
        // Story #221 ruling 2 | Time: none | Risk: the Responses path does not set the account class.
        VerifyFailure(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-5', 429, CreditBodyTok, '', 1033);
    end;

    [Test]
    procedure UnknownModelName_IsNotEchoed()
    var
        ErrorText: Text;
        PreviousLanguage: Integer;
    begin
        // Story #221 ruling 3 | Time: none | Risk: a deployment name is shown as a model (boundary: unknown and blank model).
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ErrorText := ChatError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'acct_221-deployment', 429, CreditBodyTok, '');
        Assert.AreEqual('The OpenAI account has no available credit for the configured model. A Business Central administrator should check billing for this provider account, then try again.', ErrorText, 'Unknown model.');
        ErrorText := ChatError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, '', 429, CreditBodyTok, '');
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(ErrorText.Contains('the configured model'), 'Blank model: ' + ErrorText);
    end;

    [Test]
    procedure OtherFailure_ChatTextUnchanged()
    var
        AnthropicText: Text;
        CompletionsText: Text;
        PreviousLanguage: Integer;
    begin
        // Story #221 ruling 4 | Time: none | Risk: ordinary failures lose their text (refusal: HTTP 500).
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AnthropicText := ChatError(Enum::"Bifrost LangModel Prov. ori"::Anthropic, 'claude-sonnet-4-6', 500, OtherBodyTok, '');
        CompletionsText := ChatError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', 500, OtherBodyTok, '');
        GlobalLanguage(PreviousLanguage);
        Assert.IsFalse(AnthropicText.Contains('account'), 'Anthropic 500 is not an account failure: ' + AnthropicText);
        Assert.IsTrue(CompletionsText.Contains('500'), 'The completions status text is as before: ' + CompletionsText);
    end;

    [Test]
    procedure UserLanguage_DiffersFromSession_FirstCall()
    begin
        // Story #221 AC3 | Time: none | Risk: the account text follows the session, not the user's Bifrost language.
        VerifyUserLanguage('');
    end;

    [Test]
    procedure UserLanguage_DiffersFromSession_AfterToolResult()
    begin
        // Story #221 AC3 | Time: none | Risk: only the first round of a turn uses the user's Bifrost language.
        VerifyUserLanguage(CompletionsToolTok);
    end;

    [Test]
    procedure GroupAndSetupLanguage_UsedWhenUserHasNone()
    var
        GroupCode: Code[20];
    begin
        // Story #221 AC3 | Time: none | Risk: a language set on the group, the default group or Bifrost Setup is ignored.
        GroupCode := CreateGroup(1039);
        SetUserPreference(0, GroupCode);
        VerifyChatLanguage(1033, 1039, '', 'assigned group');

        SetGroupLanguage(GroupCode, 0);
        SetDefaultGroupLanguage(1039);
        VerifyChatLanguage(1033, 1039, '', 'default group');

        SetDefaultGroupLanguage(0);
        SetSetupLanguage(1039);
        VerifyChatLanguage(1033, 1039, '', 'Bifrost Setup');

        SetUserPreference(1033, GroupCode);
        VerifyChatLanguage(1039, 1033, '', 'the user before Bifrost Setup');
    end;

    [Test]
    procedure NoBifrostLanguage_KeepsSessionLanguage()
    var
        LanguageId: Integer;
    begin
        // Story #221 AC3 | Time: none | Risk: a user without a Bifrost language loses the session language (boundary: nothing set).
        SetUserPreference(0, CreateGroup(0));
        SetDefaultGroupLanguage(0);
        SetSetupLanguage(0);
        foreach LanguageId in Languages() do
            VerifyChatLanguage(LanguageId, LanguageId, '', 'nothing set');
    end;

    [Test]
    procedure RestrictedChatUser_GetsAccountText()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        Answer: JsonObject;
        AnswerText: Text;
        PreviousLanguage: Integer;
    begin
        // Story #221 AC1, AC3 | Time: none | Risk: the replacement or its language needs rights a chat user does not have.
        SetUserPreference(1039, '');
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        CreateLanguageModel(LanguageModel, Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o');
        TestCtx.SetLanguageModel(LanguageModel.Code);
        Mock.ConfigureStatus(429, CreditBodyTok);
        BindSubscription(Mock);
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST API ori');
        LibraryLowerPermissions.AddPermissionSet('BIFROST Chat ori');
        LibraryLowerPermissions.AddPermissionSet('BIFROST LLM Chat ori');
        AnswerText := ChatProvider.SendChatMessage(Payload());
        LibraryLowerPermissions.SetOutsideO365Scope();
        UnbindSubscription(Mock);
        TestCtx.ClearLanguageModel();
        LanguageModel.Delete(true);
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(Answer.ReadFrom(AnswerText), AnswerText);
        Assert.IsTrue(Answer.GetText('error').Contains('gpt-4o'), AnswerText);
        Assert.AreEqual(PromptError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', 429, CreditBodyTok, 1039), Answer.GetText('error'), 'The restricted user gets the text in the Bifrost language.');
    end;

    local procedure VerifyUserLanguage(ToolBody: Text)
    begin
        SetUserPreference(1039, '');
        VerifyChatLanguage(1033, 1039, ToolBody, 'user');
        SetUserPreference(1033, '');
        VerifyChatLanguage(1039, 1033, ToolBody, 'user');
    end;

    /// <summary>Runs the three classes in one session language and expects the text of another; the session language stays.</summary>
    local procedure VerifyChatLanguage(SessionLanguageId: Integer; ExpectedLanguageId: Integer; ToolBody: Text; Level: Text)
    begin
        VerifyChatLanguage(SessionLanguageId, ExpectedLanguageId, 429, CreditBodyTok, ToolBody, Level);
        VerifyChatLanguage(SessionLanguageId, ExpectedLanguageId, 429, RateBodyTok, ToolBody, Level);
        VerifyChatLanguage(SessionLanguageId, ExpectedLanguageId, 401, AccessBodyTok, ToolBody, Level);
    end;

    local procedure VerifyChatLanguage(SessionLanguageId: Integer; ExpectedLanguageId: Integer; Status: Integer; Body: Text; ToolBody: Text; Level: Text)
    var
        ErrorText: Text;
        LanguageAfter: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(SessionLanguageId);
        ErrorText := ChatError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', Status, Body, ToolBody);
        LanguageAfter := GlobalLanguage();
        GlobalLanguage(PreviousLanguage);
        Assert.AreEqual(SessionLanguageId, LanguageAfter, Level + ': the session language is restored.');
        Assert.AreEqual(PromptError(Enum::"Bifrost LangModel Prov. ori"::OpenAI, 'gpt-4o', Status, Body, ExpectedLanguageId), ErrorText, StrSubstNo('%1: session %2, expected language %3.', Level, SessionLanguageId, ExpectedLanguageId));
        // A fixed word per language, so that two equal but untranslated texts cannot pass.
        Assert.AreEqual(ExpectedLanguageId = 1033, ErrorText.StartsWith('The OpenAI account'), Level + ': ' + ErrorText);
    end;

    local procedure SetUserPreference(LanguageId: Integer; GroupCode: Code[20])
    var
        UserSetup: Record "User Setup ori";
    begin
        if not UserSetup.Get(UserSecurityId()) then begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            UserSetup.Insert(true);
        end;
        UserSetup."Language Code" := LanguageCode(LanguageId);
        UserSetup."Group Code" := GroupCode;
        UserSetup.Modify(true);
    end;

    local procedure CreateGroup(LanguageId: Integer): Code[20]
    var
        BifrostGroup: Record "Bifrost Group ori";
    begin
        BifrostGroup.Init();
        BifrostGroup.Code := CopyStr('G221-' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, MaxStrLen(BifrostGroup.Code));
        BifrostGroup."Language Code" := LanguageCode(LanguageId);
        BifrostGroup.Insert(true);
        exit(BifrostGroup.Code);
    end;

    local procedure SetGroupLanguage(GroupCode: Code[20]; LanguageId: Integer)
    var
        BifrostGroup: Record "Bifrost Group ori";
    begin
        BifrostGroup.Get(GroupCode);
        BifrostGroup."Language Code" := LanguageCode(LanguageId);
        BifrostGroup.Modify(true);
    end;

    local procedure SetDefaultGroupLanguage(LanguageId: Integer)
    var
        BifrostGroup: Record "Bifrost Group ori";
        GroupCode: Code[20];
    begin
        BifrostGroup.SetRange(Default, true);
        if BifrostGroup.FindFirst() then
            GroupCode := BifrostGroup.Code
        else begin
            GroupCode := CreateGroup(0);
            BifrostGroup.Get(GroupCode);
            BifrostGroup.Default := true;
            BifrostGroup.Modify(true);
        end;
        SetGroupLanguage(GroupCode, LanguageId);
    end;

    local procedure SetSetupLanguage(LanguageId: Integer)
    var
        BifrostSetup: Record "Setup ori";
        SetupRef: RecordRef;
    begin
        BifrostSetup.GetRecordOnce();
        SetupRef.Open(Database::"Setup ori");
        SetupRef.FindFirst();
        SetupRef.Field(14).Value := LanguageCode(LanguageId); // "Default Language Code", internal to Foundation
        SetupRef.Modify(true);
    end;

    local procedure LanguageCode(LanguageId: Integer): Code[10]
    var
        Language: Record Language;
    begin
        if LanguageId = 0 then
            exit('');
        Language.SetRange("Windows Language ID", LanguageId);
        Language.FindFirst();
        exit(Language.Code);
    end;

    local procedure VerifyAllClasses(Provider: Enum "Bifrost LangModel Prov. ori"; ModelName: Text; CreditBody: Text; ToolBody: Text)
    var
        LanguageId: Integer;
    begin
        foreach LanguageId in Languages() do begin
            VerifyFailure(Provider, ModelName, 429, CreditBody, ToolBody, LanguageId);
            VerifyFailure(Provider, ModelName, 429, RateBodyTok, ToolBody, LanguageId);
            VerifyFailure(Provider, ModelName, 401, AccessBodyTok, ToolBody, LanguageId);
        end;
    end;

    local procedure VerifyFailure(Provider: Enum "Bifrost LangModel Prov. ori"; ModelName: Text; Status: Integer; Body: Text; ToolBody: Text; LanguageId: Integer)
    var
        ErrorText: Text;
        PromptText: Text;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        ErrorText := ChatError(Provider, ModelName, Status, Body, ToolBody);
        PromptText := PromptError(Provider, ModelName, Status, Body, LanguageId);
        GlobalLanguage(PreviousLanguage);
        Assert.AreEqual(PromptText, ErrorText, StrSubstNo('%1 %2 %3: the chat text equals LLM.Prompt.Complete.', Provider, Status, LanguageId));
        Assert.IsTrue(ErrorText.Contains(ModelName), 'The model is named: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains(MarkerTok), 'No provider text: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('https://'), 'No link: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('sk-ant'), 'No key: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains(Format(Status)), 'No status number: ' + ErrorText);
    end;

    /// <summary>Runs one chat turn; with a tool body the failure comes after the tool result.</summary>
    local procedure ChatError(Provider: Enum "Bifrost LangModel Prov. ori"; ModelName: Text; Status: Integer; Body: Text; ToolBody: Text) ErrorText: Text
    var
        LanguageModel: Record "Bifrost Language Model ori";
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Answer: JsonObject;
        AnswerText: Text;
    begin
        CreateLanguageModel(LanguageModel, Provider, ModelName);
        TestCtx.SetLanguageModel(LanguageModel.Code);
        if ToolBody = '' then
            Mock.ConfigureStatus(Status, Body)
        else
            // The Responses path of xAI takes its own tool answer.
            if Provider = Provider::"xAI" then
                Mock.ConfigureStatus(200, ResponsesToolTok)
            else
                Mock.ConfigureStatus(200, ToolBody);
        BindSubscription(Mock);
        AnswerText := ChatProvider.SendChatMessage(Payload());
        if ToolBody <> '' then begin
            Assert.IsTrue(Answer.ReadFrom(AnswerText), AnswerText);
            Assert.AreEqual('tool_calls', Answer.GetText('type'), AnswerText);
            Mock.ConfigureStatus(Status, Body);
            AnswerText := ChatProvider.ContinueWithToolResults(Answer.GetText('conversationState'), ToolResultsTok);
        end;
        UnbindSubscription(Mock);
        TestCtx.ClearLanguageModel();
        LanguageModel.Delete(true);
        Clear(Answer);
        Assert.IsTrue(Answer.ReadFrom(AnswerText), AnswerText);
        ErrorText := Answer.GetText('error');
    end;

    local procedure PromptError(Provider: Enum "Bifrost LangModel Prov. ori"; ModelName: Text; Status: Integer; Body: Text; LanguageId: Integer) ErrorText: Text
    var
        LanguageModel: Record "Bifrost Language Model ori";
        Dispatcher: Codeunit "Dispatcher ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        RequestContent: BigText;
        ResponseContent: BigText;
        Request: JsonObject;
        Response: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        ResponseContentType: Text[100];
        EmptyTaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        CreateLanguageModel(LanguageModel, Provider, ModelName);
        Request.Add('roleCode', LanguageModel.Code);
        Request.Add('prompt', 'Return OK');
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        Mock.ConfigureStatus(Status, Body);
        BindSubscription(Mock);
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"LLM.Prompt.Complete", Enum::"Message Version ori"::"1.0", '', '', 'text/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseContent, ResponseContentType, ResponseTime);
        UnbindSubscription(Mock);
        LanguageModel.Delete(true);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsTrue(Response.ReadFrom(ResponseText), ResponseText);
        ErrorText := Response.GetText('error');
    end;

    local procedure CreateLanguageModel(var LanguageModel: Record "Bifrost Language Model ori"; Provider: Enum "Bifrost LangModel Prov. ori"; ModelName: Text)
    var
        Secrets: Codeunit "LangModel Secrets ori";
        KeyText: Text;
        KeyValue: SecretText;
    begin
        Clear(LanguageModel);
        LanguageModel.Code := CopyStr('L221-' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, MaxStrLen(LanguageModel.Code));
        LanguageModel.Validate("Chat Provider", Provider);
        LanguageModel.Model := CopyStr(ModelName, 1, MaxStrLen(LanguageModel.Model));
        LanguageModel."Base URL" := 'https://mock221.invalid/v1';
        LanguageModel.Insert(true);
        KeyText := 'test-key';
        KeyValue := KeyText;
        Secrets.SetServiceKey(LanguageModel.Code, KeyValue);
    end;

    local procedure Languages() Result: List of [Integer]
    begin
        Result.Add(1033);
        Result.Add(1039);
    end;

    local procedure Payload() PayloadText: Text
    var
        PayloadObject: JsonObject;
        Messages: JsonArray;
        Message: JsonObject;
    begin
        Message.Add('role', 'user');
        Message.Add('content', 'QUESTION:\nSay hi.');
        Messages.Add(Message);
        PayloadObject.Add('messages', Messages);
        PayloadObject.WriteTo(PayloadText);
    end;
}
