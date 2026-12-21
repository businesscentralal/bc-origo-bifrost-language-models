namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.Text;
using System.Utilities;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests that a Responses Chat Path sends the Responses request (input, max_output_tokens, the configured URL with its
/// query) for Azure OpenAI and Custom LLM, that a chat-completions path still sends messages, and that a Responses
/// tool-call round, the continuation and the usage counts work (language-models#181 AC1, AC2). Answered by LLM 100 HTTP Mock.
/// </summary>
codeunit 96175 "LLM 181 Responses Path Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ResponsesPathTok: Label '/openai/responses?api-version=2025-04-01-preview', Locked = true;
        PayloadTok: Label '{"messages":[{"role":"user","content":"hello"}]}', Locked = true;

    [Test]
    procedure Scenario_AC01_AskPathsFiles()
    begin
        // [SCENARIO AC1] Stored-model Ask keeps the configured Responses endpoint and text attachments.
        VerifyPaths("Message Type ori"::"LLM.Prompt.Ask");
    end;

    [Test]
    procedure Scenario_AC02_CompletePathsFiles()
    begin
        // [SCENARIO AC2] Stored-model Complete uses native Responses content parts.
        VerifyPaths("Message Type ori"::"LLM.Prompt.Complete");
    end;

    [Test]
    procedure Scenario_AC03_ResponsesToolRound()
    var
        Provider: Enum "Bifrost LangModel Prov. ori";
        Locale: Integer;
    begin
        // [SCENARIO AC3] Both providers retain the endpoint, counters and usage through a read-only tool round.
        foreach Provider in TestProviders() do
            foreach Locale in TestLocales() do
                VerifyRound(Provider, Locale, false);
    end;

    [Test]
    procedure Scenario_AC04_ConfiguredAndDefaultPaths()
    var
        Provider: Enum "Bifrost LangModel Prov. ori";
        MessageType: Enum "Message Type ori";
        Locale: Integer;
    begin
        // [SCENARIO AC4] Explicit chat, default chat and a Base URL ending in /responses keep their routing.
        foreach Provider in TestProviders() do
            foreach MessageType in PromptTypes() do
                foreach Locale in TestLocales() do begin
                    VerifyRouting(Provider, MessageType, Locale, false, false);
                    VerifyRouting(Provider, MessageType, Locale, false, true);
                    VerifyRouting(Provider, MessageType, Locale, true, false);
                end;
    end;

    [Test]
    procedure Scenario_AC05_SafeProviderFailure()
    var
        Provider: Enum "Bifrost LangModel Prov. ori";
        Locale: Integer;
        Status: Integer;
    begin
        // [SCENARIO AC5] Safe classified HTTP failures and malformed replies keep run counters and redact provider data.
        foreach Provider in TestProviders() do
            foreach Locale in TestLocales() do begin
                foreach Status in FailureStatuses() do
                    VerifyFailure(Provider, Locale, Status);
                VerifyRound(Provider, Locale, true);
            end;
    end;

    [Test]
    procedure Scenario_AC06_InvalidBase64()
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Provider: Enum "Bifrost LangModel Prov. ori";
        MessageType: Enum "Message Type ori";
        Locale: Integer;
        Request: JsonObject;
        Response: JsonObject;
    begin
        // [SCENARIO AC6] Invalid inline Base64 is refused before either HTTP transport.
        foreach Provider in TestProviders() do
            foreach MessageType in PromptTypes() do
                foreach Locale in TestLocales() do begin
                    CreateStoredModel(Model, Provider, ResponsesPathTok);
                    Request := PromptRequest(Model.Code, MessageType);
                    Request.Add('file', TextFile('!!!!'));
                    Mock.Configure(ResponsesReply());
                    BindSubscription(Mock);
                    Response := Dispatch(MessageType, Request, Locale);
                    UnbindSubscription(Mock);
                    Model.Delete(true);
                    Assert.AreEqual('Error', Response.GetText('status'), Describe(Response));
                    Assert.AreEqual('InvalidParameter', Response.GetText('code'), Describe(Response));
                    Assert.AreEqual('not base64', Response.GetText('received'), Describe(Response));
                    Assert.AreEqual(0, Mock.GetCallCount(), 'No provider request for invalid Base64.');
                end;
    end;

    [Test]
    procedure SafeChatFailure_RetainsReasoningRetry()
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Response: JsonObject;
        Locale: Integer;
    begin
        // [SCENARIO AC4 edge] Returning safe metadata retains the existing one-time reasoning-effort retry.
        foreach Locale in TestLocales() do begin
            CreateStoredModel(Model, "Bifrost LangModel Prov. ori"::"Azure OpenAI", '');
            Mock.ConfigureStatus(400, '{"error":{"message":"Function tools require reasoning_effort ''none''."}}');
            Mock.ConfigureNext(200, '{"choices":[{"message":{"role":"assistant","content":"HEKLA"},"finish_reason":"stop"}]}');
            BindSubscription(Mock);
            Response := Dispatch("Message Type ori"::"LLM.Prompt.Ask", PromptRequest(Model.Code, "Message Type ori"::"LLM.Prompt.Ask"), Locale);
            UnbindSubscription(Mock);
            Model.Delete(true);
            Assert.AreEqual('Success', Response.GetText('status'), Describe(Response));
            Assert.AreEqual(2, Mock.GetCallCount(), 'Exactly one retry.');
            Assert.IsFalse(Mock.GetBody(1).Contains('reasoning_effort'), 'Original request has no reasoning override.');
            Assert.IsTrue(Mock.GetBody(2).Contains('"reasoning_effort":"none"'), 'Retry turns reasoning off.');
        end;
    end;

    local procedure TestProviders() Providers: List of [Enum "Bifrost LangModel Prov. ori"]
    begin
        Providers.Add("Bifrost LangModel Prov. ori"::"Azure OpenAI");
        Providers.Add("Bifrost LangModel Prov. ori"::"Custom LLM");
    end;

    local procedure PromptTypes() Types: List of [Enum "Message Type ori"]
    begin
        Types.Add("Message Type ori"::"LLM.Prompt.Ask");
        Types.Add("Message Type ori"::"LLM.Prompt.Complete");
    end;

    local procedure TestLocales() Locales: List of [Integer]
    begin
        Locales.Add(1033);
        Locales.Add(1039);
    end;

    local procedure FileModes() Modes: List of [Integer]
    begin
        Modes.Add(0);
        Modes.Add(1);
        Modes.Add(2);
    end;

    local procedure FailureStatuses() Statuses: List of [Integer]
    begin
        Statuses.Add(400);
        Statuses.Add(401);
        Statuses.Add(403);
        Statuses.Add(429);
        Statuses.Add(503);
        Statuses.Add(200);
    end;

    local procedure TestPaths() Paths: List of [Text]
    begin
        Paths.Add('openai/v1/responses');
        Paths.Add('/openai/responses?api-version=2025-04-01-preview');
    end;

    local procedure VerifyPaths(MessageType: Enum "Message Type ori")
    var
        Provider: Enum "Bifrost LangModel Prov. ori";
        Locale: Integer;
        FileMode: Integer;
        Path: Text;
    begin
        foreach Provider in TestProviders() do
            foreach Locale in TestLocales() do
                foreach FileMode in FileModes() do
                    foreach Path in TestPaths() do
                        VerifyStoredPrompt(Provider, MessageType, Locale, FileMode, Path);
    end;

    local procedure VerifyStoredPrompt(Provider: Enum "Bifrost LangModel Prov. ori"; MessageType: Enum "Message Type ori"; Locale: Integer; FileMode: Integer; Path: Text)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Request: JsonObject;
        Response: JsonObject;
        Body: JsonObject;
        Token: JsonToken;
        Item: JsonToken;
        Attachments: JsonArray;
        Attachment: JsonObject;
        StagingId: Guid;
        BodyText: Text;
    begin
        CreateStoredModel(Model, Provider, Path);
        ProviderBase.BuildModelChatArgument(Model, TempArgument);
        Assert.AreEqual(Model."Models Path", TempArgument."Models Path", 'Models Path is preserved.');
        Request := PromptRequest(Model.Code, MessageType);
        case FileMode of
            1:
                Request.Add('file', TextFile('SEVLTEE='));
            2:
                begin
                    StagingId := StageText();
                    Attachment.Add('stagingId', Format(StagingId, 0, 4));
                    Attachments.Add(Attachment);
                    Request.Add('attachments', Attachments);
                end;
        end;
        Mock.Configure(ResponsesReply());
        BindSubscription(Mock);
        Response := Dispatch(MessageType, Request, Locale);
        UnbindSubscription(Mock);
        Model.Delete(true);
        Assert.AreEqual('Success', Response.GetText('status'), Describe(Response));
        if MessageType = MessageType::"LLM.Prompt.Ask" then
            Assert.AreEqual('HEKLA', Response.GetText('answer'), Describe(Response))
        else
            Assert.AreEqual('HEKLA', Response.GetText('text'), Describe(Response));
        Assert.AreEqual(1, Mock.GetCallCount(), 'One provider request.');
        Assert.AreEqual('https://example.invalid/x186/' + Path.TrimStart('/'), Mock.GetUrl(1), 'Configured endpoint including query.');
        BodyText := Mock.GetBody(1);
        Body.ReadFrom(BodyText);
        Assert.IsTrue(Body.Contains('input'), 'Responses input.');
        Assert.IsTrue(Body.Contains('max_output_tokens'), 'Responses token limit.');
        Assert.IsFalse(Body.Contains('messages'), 'No chat-completions messages.');
        if MessageType = MessageType::"LLM.Prompt.Ask" then begin
            Assert.IsTrue(Body.Get('tools', Token), 'Ask offers tools.');
            Token.AsArray().Get(0, Item);
            Assert.IsTrue(Item.AsObject().Contains('name'), 'Flat Responses function definition.');
            Assert.IsFalse(Item.AsObject().Contains('function'), 'No nested chat function definition.');
        end;
        if (FileMode > 0) and ((MessageType = MessageType::"LLM.Prompt.Complete") or (Provider = Provider::"Custom LLM")) then begin
            Assert.IsTrue(BodyText.Contains('input_text'), 'Native Responses text part.');
            Assert.IsTrue(BodyText.Contains('HEKLA'), 'Decoded text reaches provider.');
            Assert.IsFalse(BodyText.Contains('SEVLTEE='), 'No encoded text payload.');
            Assert.IsFalse(BodyText.Contains('input_file'), 'Plain text is inline.');
        end else
            if FileMode > 0 then begin
                Assert.IsTrue(BodyText.Contains('input_file'), 'Ask retains the Responses file part.');
                Assert.IsTrue(BodyText.Contains('SEVLTEE='), 'Native file part retains the bytes.');
            end;
    end;

    local procedure VerifyRouting(Provider: Enum "Bifrost LangModel Prov. ori"; MessageType: Enum "Message Type ori"; Locale: Integer; BaseResponses: Boolean; ExplicitChat: Boolean)
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Response: JsonObject;
        Body: JsonObject;
        Path: Text;
    begin
        if ExplicitChat then
            Path := '/v1/chat/completions';
        CreateStoredModel(Model, Provider, Path);
        if BaseResponses then begin
            Model."Base URL" := 'https://example.invalid/x186/responses?api-version=fixture';
            Model.Modify();
            Mock.Configure(ResponsesReply());
        end else
            Mock.Configure('{"choices":[{"message":{"role":"assistant","content":"HEKLA"},"finish_reason":"stop"}]}');
        BindSubscription(Mock);
        Response := Dispatch(MessageType, PromptRequest(Model.Code, MessageType), Locale);
        UnbindSubscription(Mock);
        Model.Delete(true);
        Assert.AreEqual('Success', Response.GetText('status'), Describe(Response));
        Body.ReadFrom(Mock.GetBody(1));
        Assert.AreEqual(BaseResponses, Body.Contains('input'), 'Responses only when configured.');
        Assert.AreEqual(not BaseResponses, Body.Contains('messages'), 'Chat Completions retains messages.');
        if BaseResponses then
            Assert.AreEqual('https://example.invalid/x186/responses?api-version=fixture', Mock.GetUrl(1), 'Base URL is the endpoint.')
        else
            if ExplicitChat then
                Assert.IsTrue(Mock.GetUrl(1).EndsWith(Path), 'Configured chat path.');
    end;

    local procedure VerifyFailure(Provider: Enum "Bifrost LangModel Prov. ori"; Locale: Integer; Status: Integer)
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Response: JsonObject;
        Failure: Text;
    begin
        CreateStoredModel(Model, Provider, ResponsesPathTok);
        Failure := '{"error":{"message":"unsupported parameter input X186SENSITIVE https://private.invalid","code":"invalid_request_error"}}';
        if Status = 200 then
            Failure := 'not-json-X186SENSITIVE';
        Mock.ConfigureStatus(Status, Failure);
        BindSubscription(Mock);
        Response := Dispatch("Message Type ori"::"LLM.Prompt.Ask", PromptRequest(Model.Code, "Message Type ori"::"LLM.Prompt.Ask"), Locale);
        UnbindSubscription(Mock);
        Model.Delete(true);
        Assert.AreEqual('Error', Response.GetText('status'), Describe(Response));
        if Status = 503 then
            Assert.AreEqual('Retryable', Response.GetText('code'), Describe(Response))
        else
            case Status of
                401, 403:
                    Assert.AreEqual('PermissionDenied', Response.GetText('code'), Describe(Response));
                429:
                    Assert.AreEqual('Retryable', Response.GetText('code'), Describe(Response));
                else
                    Assert.AreEqual('PreconditionFailed', Response.GetText('code'), Describe(Response));
            end;
        Assert.AreEqual('providerError', Response.GetText('stopReason'), Describe(Response));
        Assert.AreEqual(1, Response.GetInteger('rounds'), Describe(Response));
        Assert.AreEqual(0, Response.GetInteger('toolCalls'), Describe(Response));
        Assert.AreEqual(0, Response.GetInteger('toolErrors'), Describe(Response));
        Assert.AreEqual(0, Response.GetInteger('deniedToolCalls'), Describe(Response));
        if Status <> 200 then
            Assert.IsTrue(Response.GetText('received').Contains(Format(Status, 0, 9)), Describe(Response));
        if Status = 400 then
            Assert.AreEqual('400 invalid_request_error', Response.GetText('received'), 'Status plus sanitized provider code.');
        if Status in [400, 503] then
            Assert.IsTrue(Response.GetText('error').Contains('unsupported parameter input'), 'Allowlisted diagnostic reason.');
        if Status in [401, 403, 429] then
            Assert.IsFalse(Response.GetText('error').Contains('unsupported parameter input'), 'Account failure bodies remain hidden.');
        Assert.IsFalse(Describe(Response).Contains('X186SENSITIVE'), 'No sensitive sentinel.');
        Assert.IsFalse(Describe(Response).Contains('private.invalid'), 'No provider URL.');
    end;

    local procedure VerifyRound(Provider: Enum "Bifrost LangModel Prov. ori"; Locale: Integer; Fail: Boolean)
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Response: JsonObject;
        Usage: JsonToken;
    begin
        CreateStoredModel(Model, Provider, ResponsesPathTok);
        Mock.Configure('{"output":[{"type":"function_call","call_id":"x186","name":"who_am_i","arguments":"{}"}],"usage":{"input_tokens":11,"output_tokens":7}}');
        if Fail then
            Mock.ConfigureNext(503, '{"error":{"message":"X186SENSITIVE"}}')
        else
            Mock.ConfigureNext(200, ResponsesReply());
        BindSubscription(Mock);
        Response := Dispatch("Message Type ori"::"LLM.Prompt.Ask", PromptRequest(Model.Code, "Message Type ori"::"LLM.Prompt.Ask"), Locale);
        UnbindSubscription(Mock);
        Model.Delete(true);
        Assert.AreEqual(2, Mock.GetCallCount(), 'Two provider rounds.');
        Assert.AreEqual(2, Response.GetInteger('rounds'), Describe(Response));
        Assert.AreEqual(1, Response.GetInteger('toolCalls'), Describe(Response));
        Assert.AreEqual(0, Response.GetInteger('toolErrors'), Describe(Response));
        Assert.AreEqual(Mock.GetUrl(1), Mock.GetUrl(2), 'Continuation keeps endpoint.');
        Assert.IsTrue(Mock.GetBody(2).Contains('function_call_output'), 'Tool result sent.');
        Assert.IsTrue(Response.Get('usage', Usage), 'Usage retained.');
        if Fail then begin
            Assert.AreEqual(11, Usage.AsObject().GetDecimal('input_tokens'), 'Retain first-round input usage.');
            Assert.AreEqual(7, Usage.AsObject().GetDecimal('output_tokens'), 'Retain first-round output usage.');
            Assert.AreEqual('Retryable', Response.GetText('code'), Describe(Response));
            Assert.AreEqual('providerError', Response.GetText('stopReason'), Describe(Response));
            Assert.IsFalse(Describe(Response).Contains('X186SENSITIVE'), 'Failure is redacted.');
        end else begin
            Assert.AreEqual(24, Usage.AsObject().GetDecimal('input_tokens'), 'Sum input usage across rounds.');
            Assert.AreEqual(12, Usage.AsObject().GetDecimal('output_tokens'), 'Sum output usage across rounds.');
            Assert.AreEqual('Success', Response.GetText('status'), Describe(Response));
            Assert.AreEqual('HEKLA', Response.GetText('answer'), Describe(Response));
            Assert.AreEqual('completed', Response.GetText('stopReason'), Describe(Response));
        end;
    end;

    local procedure CreateStoredModel(var Model: Record "Bifrost Language Model ori"; Provider: Enum "Bifrost LangModel Prov. ori"; Path: Text)
    var
        Secrets: Codeunit "LangModel Secrets ori";
        FixtureKey: SecretText;
        FixtureKeyTok: Label 'x186-dummy-fixture', Locked = true;
    begin
        Model.Init();
        Model.Code := CopyStr('X186' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, MaxStrLen(Model.Code));
        Model.Validate("Chat Provider", Provider);
        Model.Model := 'fixture-model';
        Model."Base URL" := 'https://example.invalid/x186';
        Model."Chat Path" := CopyStr(Path, 1, MaxStrLen(Model."Chat Path"));
        Model."Models Path" := '/openai/v1/models?api-version=fixture';
        Model.Insert(true);
        FixtureKey := Format(FixtureKeyTok);
        Secrets.SetUserKey(Model.Code, FixtureKey);
    end;

    local procedure PromptRequest(ModelCode: Code[20]; MessageType: Enum "Message Type ori") Request: JsonObject
    var
        Limits: JsonObject;
    begin
        Request.Add('roleCode', ModelCode);
        if MessageType = MessageType::"LLM.Prompt.Ask" then begin
            Request.Add('question', 'Reply with HEKLA.');
            Limits.Add('maxToolCalls', 2);
            Limits.Add('maxRounds', 3);
            Request.Add('limits', Limits);
        end else
            Request.Add('prompt', 'Reply with HEKLA.');
    end;

    local procedure TextFile(Data: Text) File: JsonObject
    begin
        File.Add('fileName', 'x186.txt');
        File.Add('mimeType', 'text/plain');
        File.Add('data', Data);
    end;

    local procedure StageText(): Guid
    var
        Staging: Codeunit "Blob Staging ori";
        Base64Convert: Codeunit "Base64 Convert";
        Blob: Codeunit "Temp Blob";
        Output: OutStream;
        Input: InStream;
    begin
        Blob.CreateOutStream(Output);
        Base64Convert.FromBase64('SEVLTEE=', Output);
        Blob.CreateInStream(Input);
        exit(Staging.Create(Input, 'x186.txt', 'text/plain', 'X186 owned fixture'));
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; Request: JsonObject; Locale: Integer) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        RequestText: Text;
        ResponseText: Text;
        ResponseContentType: Text[100];
        MessageId: Guid;
        EmptyTaskId: Guid;
        ResponseTime: Duration;
    begin
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'text/json', RequestContent, EmptyTaskId, Locale, MessageId, ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher returns JSON.');
    end;

    local procedure ResponsesReply(): Text
    begin
        exit('{"output":[{"type":"message","content":[{"type":"output_text","text":"HEKLA"}]}],"usage":{"input_tokens":13,"output_tokens":5}}');
    end;

    local procedure Describe(Response: JsonObject) Text: Text
    begin
        Response.WriteTo(Text);
    end;

    [Test]
    procedure Azure_ResponsesPath_SendsInputAndConfiguredUrl()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AzureProv: Codeunit "Azure OAI LangModel Prov. ori";
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Reply: JsonObject;
        Request: JsonObject;
        ReplyText: Text;
    begin
        // [SCENARIO AC1] Azure OpenAI with a /responses Chat Path
        SetUpArgument(TempArgument, ResponsesPathTok);
        AzureProv.SetAzureChatPath(TempArgument);
        Mock.Configure('{"output":[{"type":"message","content":[{"type":"output_text","text":"done"}]}],"usage":{"input_tokens":11,"output_tokens":7}}');
        BindSubscription(Mock);
        ReplyText := ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'api-key');
        UnbindSubscription(Mock);

        Assert.AreEqual(1, Mock.GetCallCount(), 'one request');
        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Contains('input'), 'input is sent');
        Assert.IsFalse(Request.Contains('messages'), 'messages is not sent');
        Assert.IsTrue(Request.Contains('max_output_tokens'), 'max_output_tokens is sent');
        Assert.AreEqual('https://foundry.test.local' + ResponsesPathTok, Mock.GetUrl(1), 'the configured path and query are kept');
        Assert.IsTrue(Reply.ReadFrom(ReplyText), ReplyText);
        Assert.AreEqual('done', Reply.GetText('reply'), 'reply parsed from output_text');
    end;

    [Test]
    procedure Azure_ChatCompletionsPath_SendsMessages()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AzureProv: Codeunit "Azure OAI LangModel Prov. ori";
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Request: JsonObject;
    begin
        // [SCENARIO AC1] a chat-completions path keeps today's behaviour
        SetUpArgument(TempArgument, '');
        AzureProv.SetAzureChatPath(TempArgument);
        Mock.Configure('{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"done"}}]}');
        BindSubscription(Mock);
        ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'api-key');
        UnbindSubscription(Mock);

        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Contains('messages'), 'messages is sent');
        Assert.IsFalse(Request.Contains('input'), 'input is not sent');
        Assert.IsTrue(Mock.GetUrl(1).Contains('/chat/completions'), 'chat completions URL');
    end;

    [Test]
    procedure Custom_ResponsesPath_SendsInput()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Request: JsonObject;
    begin
        // [SCENARIO AC1] Custom LLM with a /responses Chat Path
        SetUpArgument(TempArgument, '/openai/v1/responses');
        Mock.Configure('{"output":[{"type":"message","content":[{"type":"output_text","text":"done"}]}]}');
        BindSubscription(Mock);
        ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'Authorization');
        UnbindSubscription(Mock);

        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Contains('input'), 'input is sent');
        Assert.IsFalse(Request.Contains('messages'), 'messages is not sent');
        Assert.AreEqual('https://foundry.test.local/openai/v1/responses', Mock.GetUrl(1), 'configured URL');
    end;

    [Test]
    procedure Custom_ChatCompletionsPath_SendsMessages()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Request: JsonObject;
    begin
        // [SCENARIO AC1] Custom LLM with a chat-completions path
        SetUpArgument(TempArgument, '/v1/chat/completions');
        Mock.Configure('{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"done"}}]}');
        BindSubscription(Mock);
        ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'Authorization');
        UnbindSubscription(Mock);

        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Contains('messages'), 'messages is sent');
        Assert.IsFalse(Request.Contains('input'), 'input is not sent');
    end;

    [Test]
    procedure Azure_ResponsesToolRound_ContinuesAndReadsUsage()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AzureProv: Codeunit "Azure OAI LangModel Prov. ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Reply: JsonObject;
        Request: JsonObject;
        InputToken: JsonToken;
        UsageToken: JsonToken;
        ReplyText: Text;
        InTokens: Integer;
        OutTokens: Integer;
    begin
        // [SCENARIO AC2] a Responses tool-call round and its continuation on the Azure path
        SetUpArgument(TempArgument, ResponsesPathTok);
        AzureProv.SetAzureChatPath(TempArgument);
        Mock.Configure('{"output":[{"type":"function_call","call_id":"c1","name":"who_am_i","arguments":"{}"}],"usage":{"input_tokens":21,"output_tokens":5}}');
        BindSubscription(Mock);
        ReplyText := ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'api-key');
        Assert.IsTrue(Reply.ReadFrom(ReplyText), ReplyText);
        Assert.AreEqual('tool_calls', Reply.GetText('type'), 'tool call returned');
        Assert.IsTrue(Reply.Get('usage', UsageToken), 'usage returned');
        ProviderBase.ParseTokenUsage(ReplyText, InTokens, OutTokens);
        Assert.AreEqual(21, InTokens, 'input_tokens read');
        Assert.AreEqual(5, OutTokens, 'output_tokens read');

        Mock.Configure('{"output":[{"type":"message","content":[{"type":"output_text","text":"final"}]}],"usage":{"input_tokens":30,"output_tokens":9}}');
        ReplyText := ChatProxy.ContinueWithToolResults(TempArgument, Reply.GetText('conversationState'), '[{"id":"c1","result":"ok"}]', 'api-key');
        UnbindSubscription(Mock);

        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Get('input', InputToken), 'continuation sends input');
        Assert.IsFalse(Request.Contains('messages'), 'continuation sends no messages');
        Assert.IsTrue(Mock.GetBody(1).Contains('function_call_output'), 'the tool output is in the input');
        Assert.IsTrue(Mock.GetUrl(1).Contains('api-version=2025-04-01-preview'), 'query kept on continuation');
        Reply.ReadFrom(ReplyText);
        Assert.AreEqual('final', Reply.GetText('reply'), 'final reply');
        ProviderBase.ParseTokenUsage(ReplyText, InTokens, OutTokens);
        Assert.AreEqual(30, InTokens, 'continuation input_tokens');
        Assert.AreEqual(9, OutTokens, 'continuation output_tokens');
    end;

    [Test]
    procedure IsResponsesPath_ShapesAndEdges()
    var
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        // [SCENARIO] path shapes
        Assert.IsTrue(ChatProxy.IsResponsesPath('/openai/v1/responses'), 'plain');
        Assert.IsTrue(ChatProxy.IsResponsesPath('/openai/responses?api-version=x'), 'query');
        Assert.IsTrue(ChatProxy.IsResponsesPath('/OpenAI/Responses/'), 'case and trailing slash');
        Assert.IsFalse(ChatProxy.IsResponsesPath('/openai/deployments/x/chat/completions?api-version=responses'), 'query text is ignored');
        Assert.IsFalse(ChatProxy.IsResponsesPath(''), 'empty');
    end;

    [Test]
    procedure NoPath_FallsBackToV1Responses()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        // [SCENARIO AC1] OpenAI reasoning default: nothing configured keeps /v1/responses
        SetUpArgument(TempArgument, '');
        Assert.AreEqual('https://foundry.test.local/v1/responses', ChatProxy.GetResponsesUrl(TempArgument), 'default Responses URL');
        Assert.IsFalse(ChatProxy.UsesResponsesApi(TempArgument), 'no Responses path configured');
    end;

    [Test]
    procedure Azure_BlankChatPath_BaseUrlEndsInResponses_UsesResponses()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AzureProv: Codeunit "Azure OAI LangModel Prov. ori";
        ChatProxy: Codeunit "LangModel Chat Proxy ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Request: JsonObject;
    begin
        // [SCENARIO] a blank Chat Path with a Base URL ending in /responses must not become the deployment chat/completions path
        SetUpArgument(TempArgument, '');
        TempArgument."Base URL" := 'https://foundry.test.local/openai/v1/responses';
        AzureProv.SetAzureChatPath(TempArgument);
        Assert.AreEqual('', TempArgument."Chat Path", 'Chat Path stays blank');
        Mock.Configure('{"output":[{"type":"message","content":[{"type":"output_text","text":"done"}]}]}');
        BindSubscription(Mock);
        ChatProxy.SendChatMessage(TempArgument, PayloadTok, 'api-key');
        UnbindSubscription(Mock);

        Request.ReadFrom(Mock.GetBody(1));
        Assert.IsTrue(Request.Contains('input'), 'input is sent');
        Assert.IsFalse(Request.Contains('messages'), 'messages is not sent');
        Assert.AreEqual('https://foundry.test.local/openai/v1/responses', Mock.GetUrl(1), 'the Base URL is the Responses URL');
    end;

    local procedure SetUpArgument(var TempArgument: Record "Bifrost Chat Argument ori" temporary; ChatPath: Text)
    var
        KeyText: Text;
        KeyValue: SecretText;
    begin
        KeyText := 'test-key';
        KeyValue := KeyText;
        TempArgument.Init();
        TempArgument."Base URL" := 'https://foundry.test.local';
        TempArgument."Chat Path" := CopyStr(ChatPath, 1, MaxStrLen(TempArgument."Chat Path"));
        TempArgument.Model := 'test-model';
        TempArgument.SetApiKey(KeyValue);
    end;
}
