namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;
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
