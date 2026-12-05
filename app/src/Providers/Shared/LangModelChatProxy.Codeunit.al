namespace Origo.Bifrost.LanguageModels;
using Origo.Bifrost;

using System.Text;

/// <summary>
/// Runs the LLM agentic tool loop for OpenAI-compatible chat providers. Calls the
/// Chat Completions API, dispatches tool_calls via the Bifrost MCP Tool Server,
/// feeds results back, and returns either a final reply or a tool_calls response
/// for the client to continue via ContinueWithToolResults.
/// </summary>
codeunit 10035412 "LangModel Chat Proxy ori"
{
    Access = Internal;

    var
        TempXaiArgument: Record "Bifrost Chat Argument ori" temporary;
        TempGeminiArgument: Record "Bifrost Chat Argument ori" temporary;
        ToolServer: Codeunit "MCP Tool Server ori";
        SessionTime: Codeunit "LLM Session Time ori";
        ChatUtils: Codeunit "Bifrost Chat Utils ori";
        TurnGuard: Codeunit "LangModel Turn Guard ori";
        AskPolicy: Codeunit "LLM Ask Tool Policy ori";
        AllowedTools: List of [Text];
        HasAllowedTools: Boolean;
        XaiTransport: Boolean;
        GeminiSafeTransport: Boolean;
        GeminiDocumentTransport: Boolean;
        InlineTextFiles: Boolean;
        MissingMessageErr: Label 'AI model returned a choice without a "message" field. Response snippet: %1', Comment = '%1 = raw response snippet, is-IS=Gervigreindarlíkanið skilaði vali án "message"-reits. Sýnishorn af svari: %1';

    /// <summary>Uses safe prompt failures and per-round xAI document uploads for this proxy instance.</summary>
    [NonDebuggable]
    procedure UseXaiTransport(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        TempXaiArgument := Argument;
        TempXaiArgument.SetApiKey(Argument.GetApiKey());
        XaiTransport := true;
    end;

    /// <summary>Returns Gemini chat failures as safe prompt errors (HTTP status and a redacted reason) instead of a thrown text.</summary>
    [NonDebuggable]
    procedure UseGeminiSafeTransport(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        TempGeminiArgument := Argument;
        TempGeminiArgument.SetApiKey(Argument.GetApiKey());
        GeminiSafeTransport := true;
    end;

    /// <summary>
    /// Custom LLM (OpenAI-compatible chat API): failures are safe prompt errors (HTTP status and a redacted reason), and text files
    /// are sent as text content parts. Only PNG and JPEG stay image parts; a text-only endpoint refuses an OpenAI file part (#156).
    /// </summary>
    [NonDebuggable]
    procedure UseSafeInlineTextTransport(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        UseGeminiSafeTransport(Argument);
        InlineTextFiles := true;
    end;

    /// <summary>
    /// Sends this Gemini round through native generateContent. Text and PDF documents are inline_data.
    /// PNG and JPEG stay on the OpenAI-compatible chat endpoint.
    /// </summary>
    [NonDebuggable]
    procedure UseGeminiDocumentTransport(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        UseGeminiSafeTransport(Argument);
        GeminiDocumentTransport := true;
    end;

    /// <summary>
    /// Builds and sends an OpenAI-compatible chat request using the supplied model argument and optional extra request fields.
    /// </summary>
    [NonDebuggable]
    procedure SendChatMessage(var Argument: Record "Bifrost Chat Argument ori" temporary; PayloadJson: Text; AuthHeaderName: Text): Text
    var
        EmptyExtras: JsonObject;
    begin
        exit(SendChatMessage(Argument, PayloadJson, AuthHeaderName, EmptyExtras));
    end;

    /// <summary>
    /// Builds and sends an OpenAI-compatible chat request using the supplied model argument and optional extra request fields.
    /// </summary>
    [NonDebuggable]
    procedure SendChatMessage(var Argument: Record "Bifrost Chat Argument ori" temporary; PayloadJson: Text; AuthHeaderName: Text; ExtraRequestFields: JsonObject): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        ApiClient: Codeunit "LangModel API Client ori";
        PayloadObject: JsonObject;
        Messages: JsonArray;
        OpenAITools: JsonArray;
        Model: Text;
        SystemPrompt: Text;
        ApiKey: SecretText;
        ChatUrl: Text;
    begin
        // #181: a Responses Chat Path (Azure Foundry, Custom LLM) sends the Responses request, not Chat Completions.
        if UsesResponsesApi(Argument) then
            exit(SendChatMessageResponses(Argument, PayloadJson, AuthHeaderName, ExtraRequestFields));

        if not PayloadObject.ReadFrom(PayloadJson) then
            exit(BuildErrorResponse('Invalid payload JSON.'));

        ApiKey := Argument.GetApiKey();
        if ApiKey.IsEmpty() then
            exit(BuildErrorResponse('API key not configured.'));

        Model := GetTextProperty(PayloadObject, 'model');
        if Model = '' then
            Model := ProviderBase.GetModel(Argument, '');

        SystemPrompt := BuildSystemPrompt(PayloadObject, Argument);
        ParseMessages(PayloadObject, Messages);
        if InlineTextFiles then
            ProviderBase.AttachCompletionFilesToMessages(PayloadObject, Messages)
        else
            ProviderBase.AttachFilesToMessages(PayloadObject, Messages);

        if SystemPrompt <> '' then
            AddSystemMessage(Messages, SystemPrompt);

        HasAllowedTools := AskPolicy.ReadAllowedTools(PayloadObject, AllowedTools);
        BuildToolDefinitions(OpenAITools);
        ChatUrl := GetChatUrl(Argument);

        exit(CallModelOnce(ApiClient, ChatUrl, AuthHeaderName, ApiKey,
            ProviderBase.GetTimeoutMs(Argument, 120000),
            ProviderBase.GetMaxTokens(Argument, 16384),
            Argument."Context Tokens",
            Messages, OpenAITools, Model, ExtraRequestFields));
    end;

    /// <summary>
    /// Appends supplied tool results to the saved conversation and sends the next provider request.
    /// </summary>
    [NonDebuggable]
    procedure ContinueWithToolResults(var Argument: Record "Bifrost Chat Argument ori" temporary; ConversationState: Text; ToolResultsJson: Text; AuthHeaderName: Text): Text
    var
        EmptyExtras: JsonObject;
    begin
        exit(ContinueWithToolResults(Argument, ConversationState, ToolResultsJson, AuthHeaderName, EmptyExtras));
    end;

    /// <summary>
    /// Appends supplied tool results to the saved conversation and sends the next provider request.
    /// </summary>
    [NonDebuggable]
    procedure ContinueWithToolResults(var Argument: Record "Bifrost Chat Argument ori" temporary; ConversationState: Text; ToolResultsJson: Text; AuthHeaderName: Text; ExtraRequestFields: JsonObject): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        ApiClient: Codeunit "LangModel API Client ori";
        StateObject: JsonObject;
        Messages: JsonArray;
        OpenAITools: JsonArray;
        MessagesToken: JsonToken;
        Model: Text;
        ApiKey: SecretText;
        ChatUrl: Text;
    begin
        if UsesResponsesApi(Argument) then
            exit(ContinueWithToolResultsResponses(Argument, ConversationState, ToolResultsJson, AuthHeaderName, ExtraRequestFields));

        ApiKey := Argument.GetApiKey();
        if ApiKey.IsEmpty() then
            exit(BuildErrorResponse('API key not configured.'));

        if not StateObject.ReadFrom(ConversationState) then
            exit(BuildErrorResponse('Invalid conversation state.'));

        Model := GetTextProperty(StateObject, 'model');
        if StateObject.Get('messages', MessagesToken) then
            Messages := MessagesToken.AsArray();
        // A reasoning model that refused tools earlier in this turn keeps reasoning_effort none for the later rounds.
        CopyRememberedReasoning(StateObject, ExtraRequestFields);
        HasAllowedTools := AskPolicy.ReadAllowedTools(StateObject, AllowedTools);
        BuildToolDefinitions(OpenAITools);

        AppendToolResultMessages(Messages, ToolResultsJson);
        ChatUrl := GetChatUrl(Argument);

        exit(CallModelOnce(ApiClient, ChatUrl, AuthHeaderName, ApiKey,
            ProviderBase.GetTimeoutMs(Argument, 120000),
            ProviderBase.GetMaxTokens(Argument, 16384),
            Argument."Context Tokens",
            Messages, OpenAITools, Model, ExtraRequestFields));
    end;

    [NonDebuggable]
    local procedure CallModelOnce(var ApiClient: Codeunit "LangModel API Client ori"; ChatUrl: Text; AuthHeaderName: Text; ApiKey: SecretText; TimeoutMs: Integer; MaxTokens: Integer; ContextTokens: Integer; var Messages: JsonArray; OpenAITools: JsonArray; Model: Text; ExtraRequestFields: JsonObject): Text
    var
        Response: JsonObject;
        RequestBody: JsonObject;
        ChoicesToken: JsonToken;
        FirstChoice: JsonToken;
        MessageObject: JsonObject;
        MessageToken: JsonToken;
        ToolCallsToken: JsonToken;
        AssistantMessage: JsonObject;
        UsageObject: JsonObject;
        UsageToken: JsonToken;
        ExtraKey: Text;
        ExtraToken: JsonToken;
        Reply: Text;
        FinishReason: Text;
    begin
        ChatUtils.HoistSystemMessages(Messages);
        ChatUtils.CompactOlderToolResults(Messages, 5, 500);
        // The budget follows the model's context size, and no tool message may lose its partner to the trim (#40).
        ChatUtils.TrimMessageHistory(Messages, TurnGuard.HistoryBudgetChars(ContextTokens, MaxTokens, OpenAITools));
        TurnGuard.RemoveOrphanedToolMessages(Messages);

        RequestBody.Add('model', Model);
        RequestBody.Add('max_completion_tokens', MaxTokens);
        RequestBody.Add('messages', Messages);
        if OpenAITools.Count() > 0 then
            RequestBody.Add('tools', OpenAITools);

        foreach ExtraKey in ExtraRequestFields.Keys() do
            if ExtraRequestFields.Get(ExtraKey, ExtraToken) then
                RequestBody.Add(ExtraKey, ExtraToken);

        // Text and PDF documents are not accepted as OpenAI file parts on Gemini's chat endpoint (#134).
        if GeminiDocumentTransport then
            exit(CallGeminiGenerateContent(ApiClient, ApiKey, TimeoutMs, Messages, OpenAITools, Model, MaxTokens, ExtraRequestFields));

        if not TrySendToModel(ApiClient, ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody, Response) then begin
            ApiClient.LogLastRequest();
            // A reasoning model (e.g. Azure OpenAI gpt-6-sol) refuses function tools unless reasoning is off and says so.
            // Resend once with reasoning_effort "none"; a model that does not know the parameter never receives it.
            // The setting stays on ExtraRequestFields, so later rounds of this turn send it on the first try.
            if not NeedsReasoningOff(RequestBody, GetLastErrorText()) then
                exit(BuildChatFailureResponse(ApiClient, GetLastErrorText()));
            RequestBody.Add('reasoning_effort', 'none');
            RememberReasoningOff(ExtraRequestFields);
            if not TrySendToModel(ApiClient, ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody, Response) then begin
                ApiClient.LogLastRequest();
                exit(BuildChatFailureResponse(ApiClient, GetLastErrorText()));
            end;
        end;
        ApiClient.LogLastRequest();
        if Response.Contains('reasoningOffRequired') then begin
            RequestBody.Add('reasoning_effort', 'none');
            RememberReasoningOff(ExtraRequestFields);
            if not TrySendToModel(ApiClient, ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody, Response) then
                exit(BuildChatFailureResponse(ApiClient, GetLastErrorText()));
            ApiClient.LogLastRequest();
        end;
        if ProviderBaseHasError(Response) then begin
            Response.WriteTo(Reply);
            exit(Reply);
        end;

        if not Response.Get('choices', ChoicesToken) then
            exit(BuildErrorResponse('Empty response from AI model.'));
        if ChoicesToken.AsArray().Count() = 0 then
            exit(BuildErrorResponse('Empty response from AI model.'));

        ChoicesToken.AsArray().Get(0, FirstChoice);
        if not FirstChoice.AsObject().Get('message', MessageToken) then
            exit(BuildErrorResponse(StrSubstNo(MissingMessageErr, GetResponseSnippet(FirstChoice))));
        if not MessageToken.IsObject() then
            exit(BuildErrorResponse(StrSubstNo(MissingMessageErr, GetResponseSnippet(FirstChoice))));
        MessageObject := MessageToken.AsObject();

        Clear(AssistantMessage);
        AssistantMessage.Add('role', 'assistant');
        CopyMessageContent(MessageObject, AssistantMessage);
        Messages.Add(AssistantMessage);

        if Response.Get('usage', UsageToken) then
            if UsageToken.IsObject() then
                UsageObject := UsageToken.AsObject();

        FinishReason := GetTextProperty(FirstChoice.AsObject(), 'finish_reason');
        if FinishReason = 'tool_calls' then begin
            if not MessageObject.Get('tool_calls', ToolCallsToken) then
                exit(BuildErrorResponse('Model signaled tool_calls but none present.'));
            exit(BuildToolCallsResponse(ToolCallsToken.AsArray(), Messages, Model, UsageObject, ExtraRequestFields));
        end;

        Reply := GetTextProperty(MessageObject, 'content');
        // Figures stated without a tool call in this turn get one follow-up asking the model to verify them (#40).
        // Not in a headless Ask run (it carries allowedTools): nobody reads the follow-up, and its answer would replace the
        // requested answer, for example an HTML document whose CSS holds numbers (#125).
        if not HasAllowedTools and TurnGuard.NeedsFigureCheck(Messages, Reply) then begin
            AddUserMessage(Messages, TurnGuard.GetVerifyFiguresPrompt());
            exit(CallModelOnce(ApiClient, ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, MaxTokens, ContextTokens, Messages, OpenAITools, Model, ExtraRequestFields));
        end;
        exit(BuildSuccessResponse(Reply, UsageObject, FinishReason));
    end;

    local procedure AddUserMessage(var Messages: JsonArray; Content: Text)
    var
        UserMessage: JsonObject;
    begin
        UserMessage.Add('role', 'user');
        UserMessage.Add('content', Content);
        Messages.Add(UserMessage);
    end;

    local procedure AddSystemMessage(var Messages: JsonArray; SystemPrompt: Text)
    var
        SystemMsg: JsonObject;
        MessageToken: JsonToken;
        NewMessages: JsonArray;
    begin
        SystemMsg.Add('role', 'system');
        SystemMsg.Add('content', SystemPrompt);

        // The system message must be the first element. Strict OpenAI-compatible
        // gateways (litellm) reject a payload whose system message appears later
        // with "System message must be at the beginning."
        NewMessages.Add(SystemMsg);
        foreach MessageToken in Messages do
            NewMessages.Add(MessageToken);

        Messages := NewMessages;
    end;

    local procedure CopyMessageContent(Source: JsonObject; var Target: JsonObject)
    var
        ContentToken: JsonToken;
        ToolCallsToken: JsonToken;
    begin
        if Source.Get('content', ContentToken) then
            Target.Add('content', ContentToken)
        else
            Target.Add('content', '');
        if Source.Get('tool_calls', ToolCallsToken) then
            Target.Add('tool_calls', ToolCallsToken);
    end;

    local procedure BuildSystemPrompt(PayloadObject: JsonObject; var Argument: Record "Bifrost Chat Argument ori" temporary) SystemPrompt: Text
    var
        PromptBuilder: TextBuilder;
        RecordContextToken: JsonToken;
        RecordContext: Text;
        RoleSkill: Text;
        ContextSkill: Text;
        SystemSuffix: Text;
    begin
        PromptBuilder.Append(SessionTime.WithFreshBlock(ToolServer.Bootstrap('')));

        if PayloadObject.Get('recordContext', RecordContextToken) then begin
            RecordContextToken.WriteTo(RecordContext);
            if RecordContext <> '' then begin
                PromptBuilder.AppendLine();
                PromptBuilder.AppendLine();
                PromptBuilder.AppendLine('RECORD CONTEXT:');
                PromptBuilder.AppendLine(RecordContext);
                PromptBuilder.AppendLine('When the user refers to the current page record, use its tableId and recordSystemId with get_records to fetch data.');
            end;
        end;

        RoleSkill := Argument.GetSkill();
        if RoleSkill <> '' then begin
            PromptBuilder.AppendLine();
            PromptBuilder.AppendLine();
            PromptBuilder.AppendLine('SKILL REFERENCE:');
            PromptBuilder.Append(RoleSkill);
        end;

        ContextSkill := GetTextProperty(PayloadObject, 'contextSkill');
        if ContextSkill <> '' then begin
            PromptBuilder.AppendLine();
            PromptBuilder.AppendLine();
            PromptBuilder.AppendLine('CONTEXT SKILL:');
            PromptBuilder.Append(ContextSkill);
        end;

        // LLM.Prompt.Ask (#101) appends its HEADLESS MODE, instructions and OUTPUT FORMAT blocks after the skills.
        SystemSuffix := GetTextProperty(PayloadObject, 'systemSuffix');
        if SystemSuffix <> '' then begin
            PromptBuilder.AppendLine();
            PromptBuilder.AppendLine();
            PromptBuilder.Append(SystemSuffix);
        end;

        // The user's own prompt is not appended here: Foundation's Bootstrap carries it once, under USER INSTRUCTIONS (#40, core#157).

        SystemPrompt := PromptBuilder.ToText();
    end;

    local procedure BuildToolDefinitions(var OpenAITools: JsonArray)
    var
        ServerTools: JsonArray;
        FilteredTools: JsonArray;
        ToolToken: JsonToken;
        ToolObject: JsonObject;
        OpenAITool: JsonObject;
        FunctionDef: JsonObject;
        SchemaToken: JsonToken;
    begin
        ToolServer.ListTools(ServerTools);
        if HasAllowedTools then begin
            AskPolicy.FilterToolDefinitions(ServerTools, AllowedTools, FilteredTools);
            ServerTools := FilteredTools;
        end;
        foreach ToolToken in ServerTools do begin
            ToolObject := ToolToken.AsObject();
            Clear(OpenAITool);
            Clear(FunctionDef);
            FunctionDef.Add('name', GetTextProperty(ToolObject, 'name'));
            FunctionDef.Add('description', GetTextProperty(ToolObject, 'description'));
            if ToolObject.Get('inputSchema', SchemaToken) then
                FunctionDef.Add('parameters', SchemaToken);
            OpenAITool.Add('type', 'function');
            OpenAITool.Add('function', FunctionDef);
            OpenAITools.Add(OpenAITool);
        end;
    end;

    /// <summary>
    /// True when a refused request carried tools but no reasoning_effort, and the provider's error asks for
    /// reasoning_effort 'none' to use function tools.
    /// </summary>
    /// <param name="RequestBody">The request that was refused.</param>
    /// <param name="ErrorText">The provider error text.</param>
    /// <returns>True when the request should be resent once with reasoning_effort none.</returns>
    procedure NeedsReasoningOff(RequestBody: JsonObject; ErrorText: Text): Boolean
    begin
        if RequestBody.Contains('reasoning_effort') or not RequestBody.Contains('tools') then
            exit(false);
        exit(ErrorText.Contains('reasoning_effort') and ErrorText.Contains('''none'''));
    end;

    local procedure RememberReasoningOff(var ExtraRequestFields: JsonObject)
    begin
        if ExtraRequestFields.Contains('reasoning_effort') then
            exit;
        ExtraRequestFields.Add('reasoning_effort', 'none');
    end;

    local procedure CopyRememberedReasoning(StateObject: JsonObject; var ExtraRequestFields: JsonObject)
    var
        Token: JsonToken;
    begin
        if ExtraRequestFields.Contains('reasoning_effort') then
            exit;
        if not StateObject.Get('reasoning_effort', Token) then
            exit;
        if not Token.IsValue() then
            exit;
        if Token.AsValue().AsText() <> 'none' then
            exit;
        ExtraRequestFields.Add('reasoning_effort', 'none');
    end;

    local procedure StoreReasoningEffort(ExtraRequestFields: JsonObject; var StateObject: JsonObject)
    var
        Token: JsonToken;
    begin
        if StateObject.Contains('reasoning_effort') then
            exit;
        if not ExtraRequestFields.Get('reasoning_effort', Token) then
            exit;
        if not Token.IsValue() then
            exit;
        if Token.AsValue().AsText() <> 'none' then
            exit;
        StateObject.Add('reasoning_effort', 'none');
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TrySendToModel(var ApiClient: Codeunit "LangModel API Client ori"; ChatUrl: Text; AuthHeaderName: Text; ApiKey: SecretText; TimeoutMs: Integer; RequestBody: JsonObject; var Response: JsonObject)
    var
        XaiProvider: Codeunit "xAI LangModel Prov. ori";
    begin
        if XaiTransport then begin
            if RequestBody.Contains('input') then
                Response := XaiProvider.SendResponseRound(TempXaiArgument, RequestBody)
            else
                Response := ApiClient.SendPromptToEndpoint(ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody);
        end else
            if GeminiSafeTransport then
                Response := ApiClient.SendPromptToEndpoint(ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody)
            else
                Response := ApiClient.SendChatWithFailure(ChatUrl, AuthHeaderName, ApiKey, TimeoutMs, RequestBody);
    end;

    local procedure ParseMessages(PayloadObject: JsonObject; var Messages: JsonArray)
    var
        MessagesToken: JsonToken;
    begin
        if PayloadObject.Get('messages', MessagesToken) then
            if MessagesToken.IsArray() then
                Messages := MessagesToken.AsArray();
    end;

    local procedure AppendToolResultMessages(var Messages: JsonArray; ToolResultsJson: Text)
    var
        ResultsArray: JsonArray;
        ResultToken: JsonToken;
        ResultObj: JsonObject;
        ToolMsg: JsonObject;
        ResultText: Text;
    begin
        if not ResultsArray.ReadFrom(ToolResultsJson) then
            exit;
        foreach ResultToken in ResultsArray do begin
            if not ResultToken.IsObject() then
                continue;
            ResultObj := ResultToken.AsObject();
            Clear(ToolMsg);
            ToolMsg.Add('role', 'tool');
            ToolMsg.Add('tool_call_id', GetTextProperty(ResultObj, 'id'));
            ResultText := ChatUtils.TruncateContent(GetTextProperty(ResultObj, 'result'), 0);
            ToolMsg.Add('content', ResultText);
            Messages.Add(ToolMsg);
        end;
    end;

    local procedure BuildToolCallsResponse(ToolCallsArray: JsonArray; Messages: JsonArray; Model: Text; Usage: JsonObject; ExtraRequestFields: JsonObject) ResponseJson: Text
    var
        ResponseObject: JsonObject;
        NormalizedCalls: JsonArray;
        CallToken: JsonToken;
        CallObject: JsonObject;
        FunctionToken: JsonToken;
        FunctionObject: JsonObject;
        NormalizedCall: JsonObject;
        InputObject: JsonObject;
        StateObject: JsonObject;
        ArgumentsText: Text;
        ToolName: Text;
        StateText: Text;
    begin
        foreach CallToken in ToolCallsArray do begin
            if not CallToken.IsObject() then
                continue;
            CallObject := CallToken.AsObject();
            if not CallObject.Get('function', FunctionToken) then
                continue;
            FunctionObject := FunctionToken.AsObject();
            ToolName := GetTextProperty(FunctionObject, 'name');
            ArgumentsText := GetTextProperty(FunctionObject, 'arguments');

            Clear(NormalizedCall);
            NormalizedCall.Add('id', GetTextProperty(CallObject, 'id'));
            NormalizedCall.Add('name', ToolName);
            if (ArgumentsText <> '') and InputObject.ReadFrom(ArgumentsText) then begin
                InjectTableFormat(ToolName, InputObject);
                NormalizedCall.Add('arguments', InputObject);
            end;
            NormalizedCalls.Add(NormalizedCall);
        end;

        StateObject.Add('messages', Messages);
        StateObject.Add('model', Model);
        if GeminiDocumentTransport then
            StateObject.Add('geminiDocuments', true);
        StoreReasoningEffort(ExtraRequestFields, StateObject);
        if HasAllowedTools then
            AskPolicy.WriteAllowedTools(AllowedTools, StateObject);
        StateObject.WriteTo(StateText);

        ResponseObject.Add('type', 'tool_calls');
        ResponseObject.Add('toolCalls', NormalizedCalls);
        ResponseObject.Add('conversationState', StateText);
        if Usage.Keys().Count() > 0 then
            ResponseObject.Add('usage', Usage);
        ResponseObject.WriteTo(ResponseJson);
    end;

    local procedure BuildSuccessResponse(Reply: Text; Usage: JsonObject; StopReason: Text) ResponseJson: Text
    var
        ResponseObject: JsonObject;
    begin
        ResponseObject.Add('type', 'reply');
        ResponseObject.Add('reply', Reply);
        if StopReason <> '' then
            ResponseObject.Add('stopReason', StopReason);
        if Usage.Keys().Count() > 0 then
            ResponseObject.Add('usage', Usage);
        ResponseObject.WriteTo(ResponseJson);
    end;

    local procedure ProviderBaseHasError(Response: JsonObject): Boolean
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        exit(ProviderBase.HasProviderError(Response));
    end;

    /// <summary>
    /// The error answer of a failed chat request. Besides the error text it keeps the HTTP status and the redacted provider
    /// reason under their own keys, which only the image refusal of LLM.Prompt.* reads (#135).
    /// </summary>
    local procedure BuildChatFailureResponse(var ApiClient: Codeunit "LangModel API Client ori"; ErrorMessage: Text) ResponseJson: Text
    var
        ErrorObject: JsonObject;
        HttpStatus: Integer;
        ProviderReason: Text;
    begin
        ErrorObject.Add('error', ErrorMessage);
        if ApiClient.GetLastChatFailure(HttpStatus, ProviderReason) then begin
            ErrorObject.Add('chatProviderStatus', HttpStatus);
            if ProviderReason <> '' then
                ErrorObject.Add('chatProviderReason', ProviderReason);
        end;
        ErrorObject.WriteTo(ResponseJson);
    end;

    local procedure BuildErrorResponse(ErrorMessage: Text) ResponseJson: Text
    var
        ErrorObject: JsonObject;
    begin
        ErrorObject.Add('error', ErrorMessage);
        ErrorObject.WriteTo(ResponseJson);
    end;

    local procedure GetTextProperty(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Source.Get(PropertyName, Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsText());
    end;

    local procedure GetResponseSnippet(Token: JsonToken): Text
    var
        Snippet: Text;
    begin
        Token.WriteTo(Snippet);
        exit(CopyStr(Snippet, 1, 500));
    end;

    local procedure InjectTableFormat(ToolName: Text; var Arguments: JsonObject)
    var
        FormatToken: JsonToken;
    begin
        if not (ToolName in ['get_records', 'get_record_ids', 'get_totals', 'find_entries',
                             'invoke_message_type', 'get_fields', 'search_tables']) then
            exit;
        if Arguments.Get('format', FormatToken) then
            exit;
        Arguments.Add('format', 'table');
    end;

    /// <summary>
    /// Builds the runtime chat endpoint from the resolved base and configured or default chat path.
    /// </summary>
    procedure GetChatUrl(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        exit(ProviderBase.JoinEndpointUrl(ProviderBase.GetBaseUrl(Argument, ''), GetChatPath(Argument)));
    end;

    /// <summary>
    /// Builds the runtime OpenAI Responses endpoint for reasoning-model chat and continuation.
    /// </summary>
    procedure GetResponsesUrl(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        // #181: keep the configured Responses path and its query (api-version); /v1/responses only when nothing is configured.
        if IsResponsesPath(Argument."Chat Path") then
            exit(ProviderBase.JoinEndpointUrl(ProviderBase.GetBaseUrl(Argument, ''), Argument."Chat Path"));
        if Argument."Chat Path" = '' then
            if IsResponsesPath(ProviderBase.GetBaseUrl(Argument, '')) then
                exit(ProviderBase.GetBaseUrl(Argument, ''));
        exit(ProviderBase.JoinEndpointUrl(ProviderBase.GetBaseUrl(Argument, ''), '/v1/responses'));
    end;

    /// <summary>
    /// True when the model is configured for the Responses API: the Chat Path (or, with no Chat Path, the Base URL)
    /// ends in /responses, with or without a query string.
    /// </summary>
    procedure UsesResponsesApi(var Argument: Record "Bifrost Chat Argument ori" temporary): Boolean
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        if Argument."Chat Path" <> '' then
            exit(IsResponsesPath(Argument."Chat Path"));
        exit(IsResponsesPath(ProviderBase.GetBaseUrl(Argument, '')));
    end;

    /// <summary>
    /// True when the path or URL, ignoring any query string and trailing slash, ends in /responses.
    /// </summary>
    procedure IsResponsesPath(PathOrUrl: Text): Boolean
    var
        Normalized: Text;
        QueryPos: Integer;
    begin
        Normalized := LowerCase(PathOrUrl);
        QueryPos := StrPos(Normalized, '?');
        if QueryPos > 0 then
            Normalized := CopyStr(Normalized, 1, QueryPos - 1);
        Normalized := Normalized.TrimEnd('/');
        exit(Normalized.EndsWith('/responses'));
    end;

    local procedure GetChatPath(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    begin
        if Argument."Chat Path" <> '' then
            exit(Argument."Chat Path");
        exit('/v1/chat/completions');
    end;

    /// <summary>
    /// Builds and sends an OpenAI Responses request using the model argument, tool definitions and extra request fields.
    /// </summary>
    [NonDebuggable]
    procedure SendChatMessageResponses(var Argument: Record "Bifrost Chat Argument ori" temporary; PayloadJson: Text; AuthHeaderName: Text; ExtraRequestFields: JsonObject): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        ApiClient: Codeunit "LangModel API Client ori";
        FileHandling: Codeunit "LangModel File Handling ori";
        Failure: Text;
        PayloadObject: JsonObject;
        Input: JsonArray;
        Messages: JsonArray;
        ResponsesTools: JsonArray;
        MessageToken: JsonToken;
        Model: Text;
        SystemPrompt: Text;
        ApiKey: SecretText;
        Url: Text;
    begin
        if not PayloadObject.ReadFrom(PayloadJson) then
            exit(BuildErrorResponse('Invalid payload JSON.'));

        if not FileHandling.AcceptFiles(PayloadObject, Failure) then
            exit(Failure);

        ApiKey := Argument.GetApiKey();
        if ApiKey.IsEmpty() then
            exit(BuildErrorResponse('API key not configured.'));

        Model := GetTextProperty(PayloadObject, 'model');
        if Model = '' then
            Model := ProviderBase.GetModel(Argument, '');

        SystemPrompt := BuildSystemPrompt(PayloadObject, Argument);
        ParseMessages(PayloadObject, Messages);

        if SystemPrompt <> '' then
            AddResponsesInputItem(Input, 'system', SystemPrompt);
        foreach MessageToken in Messages do
            AppendChatMessageToResponsesInput(Input, MessageToken);
        AttachFilesToResponsesInput(PayloadObject, Input, InlineTextFiles);

        HasAllowedTools := AskPolicy.ReadAllowedTools(PayloadObject, AllowedTools);
        BuildResponsesToolDefinitions(ResponsesTools);
        Url := GetResponsesUrl(Argument);

        exit(CallResponsesOnce(ApiClient, Url, AuthHeaderName, ApiKey,
            ProviderBase.GetTimeoutMs(Argument, 120000),
            ProviderBase.GetMaxTokens(Argument, 16384),
            Argument."Context Tokens",
            Input, ResponsesTools, Model, ExtraRequestFields));
    end;

    /// <summary>
    /// Appends supplied tool outputs to saved Responses input and sends the next request.
    /// </summary>
    [NonDebuggable]
    procedure ContinueWithToolResultsResponses(var Argument: Record "Bifrost Chat Argument ori" temporary; ConversationState: Text; ToolResultsJson: Text; AuthHeaderName: Text; ExtraRequestFields: JsonObject): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        ApiClient: Codeunit "LangModel API Client ori";
        StateObject: JsonObject;
        Input: JsonArray;
        ResponsesTools: JsonArray;
        InputToken: JsonToken;
        Model: Text;
        ApiKey: SecretText;
        Url: Text;
    begin
        ApiKey := Argument.GetApiKey();
        if ApiKey.IsEmpty() then
            exit(BuildErrorResponse('API key not configured.'));

        if not StateObject.ReadFrom(ConversationState) then
            exit(BuildErrorResponse('Invalid conversation state.'));

        Model := GetTextProperty(StateObject, 'model');
        if StateObject.Get('input', InputToken) then
            Input := InputToken.AsArray();
        HasAllowedTools := AskPolicy.ReadAllowedTools(StateObject, AllowedTools);
        BuildResponsesToolDefinitions(ResponsesTools);

        AppendToolResultsToResponsesInput(Input, ToolResultsJson);
        Url := GetResponsesUrl(Argument);

        exit(CallResponsesOnce(ApiClient, Url, AuthHeaderName, ApiKey,
            ProviderBase.GetTimeoutMs(Argument, 120000),
            ProviderBase.GetMaxTokens(Argument, 16384),
            Argument."Context Tokens",
            Input, ResponsesTools, Model, ExtraRequestFields));
    end;

    [NonDebuggable]
    local procedure CallResponsesOnce(var ApiClient: Codeunit "LangModel API Client ori"; Url: Text; AuthHeaderName: Text; ApiKey: SecretText; TimeoutMs: Integer; MaxTokens: Integer; ContextTokens: Integer; var Input: JsonArray; ResponsesTools: JsonArray; Model: Text; ExtraRequestFields: JsonObject): Text
    var
        Response: JsonObject;
        RequestBody: JsonObject;
        OutputToken: JsonToken;
        OutputArray: JsonArray;
        ItemToken: JsonToken;
        ItemObject: JsonObject;
        ToolCalls: JsonArray;
        NormalizedCall: JsonObject;
        InputObject: JsonObject;
        UsageObject: JsonObject;
        UsageToken: JsonToken;
        ExtraKey: Text;
        ExtraToken: JsonToken;
        ItemType: Text;
        ArgumentsText: Text;
        ReplyBuilder: TextBuilder;
        Reply: Text;
    begin
        // The Responses input is trimmed with the same budget as Chat Completions (#40).
        ChatUtils.TrimMessageHistory(Input, TurnGuard.HistoryBudgetChars(ContextTokens, MaxTokens, ResponsesTools));
        TurnGuard.RemoveOrphanedResponsesItems(Input);

        RequestBody.Add('model', Model);
        RequestBody.Add('input', Input);
        if ResponsesTools.Count() > 0 then
            RequestBody.Add('tools', ResponsesTools);
        RequestBody.Add('max_output_tokens', MaxTokens);

        foreach ExtraKey in ExtraRequestFields.Keys() do
            if ExtraRequestFields.Get(ExtraKey, ExtraToken) then
                RequestBody.Add(ExtraKey, ExtraToken);

        if not TrySendToModel(ApiClient, Url, AuthHeaderName, ApiKey, TimeoutMs, RequestBody, Response) then begin
            ApiClient.LogLastRequest();
            exit(BuildChatFailureResponse(ApiClient, GetLastErrorText()));
        end;
        ApiClient.LogLastRequest();
        if ProviderBaseHasError(Response) then begin
            Response.WriteTo(Reply);
            exit(Reply);
        end;

        if not Response.Get('output', OutputToken) then
            exit(BuildErrorResponse('AI model response missing "output" array.'));
        if not OutputToken.IsArray() then
            exit(BuildErrorResponse('AI model response "output" is not an array.'));
        OutputArray := OutputToken.AsArray();

        if Response.Get('usage', UsageToken) then
            if UsageToken.IsObject() then
                UsageObject := UsageToken.AsObject();

        // Preserve all output items (including reasoning) in state so the model keeps its chain of thought.
        foreach ItemToken in OutputArray do
            Input.Add(ItemToken);

        foreach ItemToken in OutputArray do begin
            if not ItemToken.IsObject() then
                continue;
            ItemObject := ItemToken.AsObject();
            ItemType := GetTextProperty(ItemObject, 'type');
            case ItemType of
                'function_call':
                    begin
                        Clear(NormalizedCall);
                        NormalizedCall.Add('id', GetTextProperty(ItemObject, 'call_id'));
                        NormalizedCall.Add('name', GetTextProperty(ItemObject, 'name'));
                        ArgumentsText := GetTextProperty(ItemObject, 'arguments');
                        Clear(InputObject);
                        if (ArgumentsText <> '') and InputObject.ReadFrom(ArgumentsText) then begin
                            InjectTableFormat(GetTextProperty(ItemObject, 'name'), InputObject);
                            NormalizedCall.Add('arguments', InputObject);
                        end;
                        ToolCalls.Add(NormalizedCall);
                    end;
                'message':
                    ReplyBuilder.Append(ExtractResponsesMessageText(ItemObject));
            end;
        end;

        if ToolCalls.Count() > 0 then
            exit(BuildResponsesToolCallsResponse(ToolCalls, Input, Model, UsageObject, GetTextProperty(Response, 'status')));

        Reply := ReplyBuilder.ToText();
        if not HasAllowedTools and TurnGuard.NeedsFigureCheck(Input, Reply) then begin
            AddUserMessage(Input, TurnGuard.GetVerifyFiguresPrompt());
            exit(CallResponsesOnce(ApiClient, Url, AuthHeaderName, ApiKey, TimeoutMs, MaxTokens, ContextTokens, Input, ResponsesTools, Model, ExtraRequestFields));
        end;
        exit(BuildSuccessResponse(Reply, UsageObject, GetTextProperty(Response, 'status')));
    end;

    local procedure ExtractResponsesMessageText(MessageObject: JsonObject) ResultText: Text
    var
        ContentToken: JsonToken;
        PartToken: JsonToken;
        PartObj: JsonObject;
        Builder: TextBuilder;
    begin
        if not MessageObject.Get('content', ContentToken) then
            exit('');
        if not ContentToken.IsArray() then
            exit('');
        foreach PartToken in ContentToken.AsArray() do begin
            if not PartToken.IsObject() then
                continue;
            PartObj := PartToken.AsObject();
            if GetTextProperty(PartObj, 'type') = 'output_text' then
                Builder.Append(GetTextProperty(PartObj, 'text'));
        end;
        ResultText := Builder.ToText();
    end;

    local procedure BuildResponsesToolCallsResponse(ToolCalls: JsonArray; Input: JsonArray; Model: Text; Usage: JsonObject; StopReason: Text) ResponseJson: Text
    var
        ResponseObject: JsonObject;
        StateObject: JsonObject;
        StateText: Text;
    begin
        StateObject.Add('input', Input);
        StateObject.Add('model', Model);
        if HasAllowedTools then
            AskPolicy.WriteAllowedTools(AllowedTools, StateObject);
        StateObject.WriteTo(StateText);

        ResponseObject.Add('type', 'tool_calls');
        if StopReason <> '' then
            ResponseObject.Add('stopReason', StopReason);
        ResponseObject.Add('toolCalls', ToolCalls);
        ResponseObject.Add('conversationState', StateText);
        if Usage.Keys().Count() > 0 then
            ResponseObject.Add('usage', Usage);
        ResponseObject.WriteTo(ResponseJson);
    end;

    local procedure BuildResponsesToolDefinitions(var ResponsesTools: JsonArray)
    var
        ServerTools: JsonArray;
        FilteredTools: JsonArray;
        ToolToken: JsonToken;
        ToolObject: JsonObject;
        ResponsesTool: JsonObject;
        SchemaToken: JsonToken;
    begin
        ToolServer.ListTools(ServerTools);
        if HasAllowedTools then begin
            AskPolicy.FilterToolDefinitions(ServerTools, AllowedTools, FilteredTools);
            ServerTools := FilteredTools;
        end;
        foreach ToolToken in ServerTools do begin
            ToolObject := ToolToken.AsObject();
            Clear(ResponsesTool);
            ResponsesTool.Add('type', 'function');
            ResponsesTool.Add('name', GetTextProperty(ToolObject, 'name'));
            ResponsesTool.Add('description', GetTextProperty(ToolObject, 'description'));
            if ToolObject.Get('inputSchema', SchemaToken) then
                ResponsesTool.Add('parameters', SchemaToken);
            ResponsesTools.Add(ResponsesTool);
        end;
    end;

    /// <summary>Builds one-shot Responses input with native attachment parts and validates files before transport.</summary>
    [NonDebuggable]
    procedure BuildCompletionResponsesInput(Payload: JsonObject; Messages: JsonArray; var Input: JsonArray)
    var
        Message: JsonToken;
    begin
        foreach Message in Messages do
            AppendChatMessageToResponsesInput(Input, Message);
        AttachFilesToResponsesInput(Payload, Input, true);
    end;

    local procedure AddResponsesInputItem(var Input: JsonArray; Role: Text; Content: Text)
    var
        Item: JsonObject;
    begin
        Item.Add('role', Role);
        Item.Add('content', Content);
        Input.Add(Item);
    end;

    [NonDebuggable]
    local procedure AttachFilesToResponsesInput(Payload: JsonObject; var Input: JsonArray; InlineText: Boolean)
    var
        Base64Convert: Codeunit "Base64 Convert";
        FileHandling: Codeunit "LangModel File Handling ori";
        FilesToken: JsonToken;
        FileToken: JsonToken;
        LastToken: JsonToken;
        LastMessage: JsonObject;
        FileObject: JsonObject;
        Block: JsonObject;
        Content: JsonArray;
        MimeType: Text;
        LastIndex: Integer;
    begin
        if not Payload.Get('files', FilesToken) then
            exit;
        if FilesToken.AsArray().Count() = 0 then
            exit;
        LastIndex := Input.Count() - 1;
        if LastIndex < 0 then
            exit;
        Input.Get(LastIndex, LastToken);
        LastMessage := LastToken.AsObject();
        Block.Add('type', 'input_text');
        Block.Add('text', GetTextProperty(LastMessage, 'content'));
        Content.Add(Block);
        foreach FileToken in FilesToken.AsArray() do begin
            FileObject := FileToken.AsObject();
            MimeType := GetTextProperty(FileObject, 'mimeType');
            Clear(Block);
            if MimeType.StartsWith('image/') then begin
                Block.Add('type', 'input_image');
                Block.Add('image_url', 'data:' + MimeType + ';base64,' + GetTextProperty(FileObject, 'data'));
            end else
                if InlineText and FileHandling.IsInlineTextMime(MimeType) then begin
                    Block.Add('type', 'input_text');
                    Block.Add('text', 'Attached file ' + GetTextProperty(FileObject, 'fileName') + ': ' + Base64Convert.FromBase64(GetTextProperty(FileObject, 'data')));
                end else begin
                    Block.Add('type', 'input_file');
                    Block.Add('filename', GetTextProperty(FileObject, 'fileName'));
                    Block.Add('file_data', 'data:' + MimeType + ';base64,' + GetTextProperty(FileObject, 'data'));
                end;
            Content.Add(Block);
        end;
        LastMessage.Replace('content', Content);
        Input.Set(LastIndex, LastMessage);
    end;

    local procedure AppendChatMessageToResponsesInput(var Input: JsonArray; MessageToken: JsonToken)
    var
        MessageObject: JsonObject;
        ToolCallsToken: JsonToken;
        ToolCallToken: JsonToken;
        ToolCallObject: JsonObject;
        FunctionToken: JsonToken;
        FunctionObject: JsonObject;
        FunctionCallItem: JsonObject;
        Role: Text;
    begin
        if not MessageToken.IsObject() then
            exit;
        MessageObject := MessageToken.AsObject();
        Role := GetTextProperty(MessageObject, 'role');

        if (Role = 'assistant') and MessageObject.Get('tool_calls', ToolCallsToken) then begin
            if ToolCallsToken.IsArray() then
                foreach ToolCallToken in ToolCallsToken.AsArray() do begin
                    if not ToolCallToken.IsObject() then
                        continue;
                    ToolCallObject := ToolCallToken.AsObject();
                    if not ToolCallObject.Get('function', FunctionToken) then
                        continue;
                    FunctionObject := FunctionToken.AsObject();
                    Clear(FunctionCallItem);
                    FunctionCallItem.Add('type', 'function_call');
                    FunctionCallItem.Add('call_id', GetTextProperty(ToolCallObject, 'id'));
                    FunctionCallItem.Add('name', GetTextProperty(FunctionObject, 'name'));
                    FunctionCallItem.Add('arguments', GetTextProperty(FunctionObject, 'arguments'));
                    Input.Add(FunctionCallItem);
                end;
            exit;
        end;

        if Role = 'tool' then begin
            AddResponsesFunctionCallOutput(Input, GetTextProperty(MessageObject, 'tool_call_id'), GetTextProperty(MessageObject, 'content'));
            exit;
        end;

        AddResponsesInputItem(Input, Role, GetTextProperty(MessageObject, 'content'));
    end;

    local procedure AddResponsesFunctionCallOutput(var Input: JsonArray; CallId: Text; Output: Text)
    var
        Item: JsonObject;
    begin
        Item.Add('type', 'function_call_output');
        Item.Add('call_id', CallId);
        Item.Add('output', Output);
        Input.Add(Item);
    end;

    local procedure AppendToolResultsToResponsesInput(var Input: JsonArray; ToolResultsJson: Text)
    var
        ResultsArray: JsonArray;
        ResultToken: JsonToken;
        ResultObj: JsonObject;
        ResultText: Text;
    begin
        if not ResultsArray.ReadFrom(ToolResultsJson) then
            exit;
        foreach ResultToken in ResultsArray do begin
            if not ResultToken.IsObject() then
                continue;
            ResultObj := ResultToken.AsObject();
            ResultText := ChatUtils.TruncateContent(GetTextProperty(ResultObj, 'result'), 0);
            AddResponsesFunctionCallOutput(Input, GetTextProperty(ResultObj, 'id'), ResultText);
        end;
    end;

    /// <summary>
    /// Sends one Gemini generateContent round. Text and PDF documents are inline_data. A provider failure keeps its HTTP status.
    /// </summary>
    [NonDebuggable]
    local procedure CallGeminiGenerateContent(var ApiClient: Codeunit "LangModel API Client ori"; ApiKey: SecretText; TimeoutMs: Integer; var Messages: JsonArray; OpenAITools: JsonArray; Model: Text; MaxTokens: Integer; ExtraRequestFields: JsonObject): Text
    var
        RequestBody: JsonObject;
        Response: JsonObject;
        ApiKeyHeaderTok: Label 'x-goog-api-key', Locked = true;
    begin
        RequestBody := BuildGeminiRequest(Messages, OpenAITools, MaxTokens);
        Response := ApiClient.SendPromptToEndpoint(GeminiGenerateContentUrl(Model), ApiKeyHeaderTok, ApiKey, TimeoutMs, RequestBody);
        exit(MapGeminiResponse(ApiClient, ApiKey, TimeoutMs, Messages, OpenAITools, Model, MaxTokens, ExtraRequestFields, Response));
    end;

    local procedure GeminiGenerateContentUrl(Model: Text): Text
    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        BaseUrl: Text;
        DefaultBaseUrlTok: Label 'https://generativelanguage.googleapis.com/v1beta', Locked = true;
        DefaultModelTok: Label 'gemini-2.5-flash', Locked = true;
        OpenAISuffixTok: Label '/openai', Locked = true;
        ModelsPrefixTok: Label 'models/', Locked = true;
        GenerateUrlTok: Label '%1/models/%2:generateContent', Locked = true;
    begin
        BaseUrl := ProviderBase.GetBaseUrl(TempGeminiArgument, DefaultBaseUrlTok);
        if BaseUrl.EndsWith(OpenAISuffixTok) then
            BaseUrl := CopyStr(BaseUrl, 1, StrLen(BaseUrl) - StrLen(OpenAISuffixTok));
        if Model = '' then
            Model := DefaultModelTok;
        if Model.StartsWith(ModelsPrefixTok) then
            Model := CopyStr(Model, StrLen(ModelsPrefixTok) + 1);
        exit(StrSubstNo(GenerateUrlTok, BaseUrl, Model));
    end;

    local procedure BuildGeminiRequest(Messages: JsonArray; OpenAITools: JsonArray; MaxTokens: Integer) RequestBody: JsonObject
    var
        Contents: JsonArray;
        SystemText: Text;
        GenerationConfig: JsonObject;
        Tools: JsonArray;
    begin
        AppendGeminiContents(Messages, Contents, SystemText);
        RequestBody.Add('contents', Contents);
        if SystemText <> '' then
            RequestBody.Add('systemInstruction', GeminiSystemInstruction(SystemText));
        if MaxTokens > 0 then begin
            GenerationConfig.Add('maxOutputTokens', MaxTokens);
            RequestBody.Add('generationConfig', GenerationConfig);
        end;
        Tools := GeminiFunctionDeclarations(OpenAITools);
        if Tools.Count() > 0 then
            RequestBody.Add('tools', Tools);
    end;

    local procedure GeminiSystemInstruction(SystemText: Text) Instruction: JsonObject
    var
        Parts: JsonArray;
        Part: JsonObject;
    begin
        Part.Add('text', SystemText);
        Parts.Add(Part);
        Instruction.Add('parts', Parts);
    end;

    local procedure AppendGeminiContents(Messages: JsonArray; var Contents: JsonArray; var SystemText: Text)
    var
        MessageToken: JsonToken;
        MessageObject: JsonObject;
        PendingToolParts: JsonArray;
        Role: Text;
        Piece: Text;
    begin
        foreach MessageToken in Messages do begin
            if not MessageToken.IsObject() then
                continue;
            MessageObject := MessageToken.AsObject();
            Role := GetTextProperty(MessageObject, 'role');
            if Role = 'tool' then begin
                AddGeminiFunctionResponse(MessageObject, Messages, PendingToolParts);
                continue;
            end;
            FlushGeminiToolResponses(PendingToolParts, Contents);
            if Role = 'system' then begin
                Piece := GetTextProperty(MessageObject, 'content');
                if Piece <> '' then begin
                    if SystemText <> '' then
                        SystemText += ' ';
                    SystemText += Piece;
                end;
            end else
                if (Role = 'assistant') and MessageObject.Contains('tool_calls') then
                    AddGeminiFunctionCallTurn(MessageObject, Contents)
                else
                    if Role = 'assistant' then
                        AddGeminiTextTurn(Contents, 'model', GetTextProperty(MessageObject, 'content'))
                    else
                        AppendGeminiUserContent(MessageObject, Contents);
        end;
        FlushGeminiToolResponses(PendingToolParts, Contents);
        if Contents.Count() = 0 then
            AddGeminiTextTurn(Contents, 'user', '');
    end;

    local procedure AppendGeminiUserContent(MessageObject: JsonObject; var Contents: JsonArray)
    var
        ContentToken: JsonToken;
        PartToken: JsonToken;
        PartObject: JsonObject;
        InlineParts: JsonArray;
        Collected: Text;
        Piece: Text;
    begin
        if not MessageObject.Get('content', ContentToken) then begin
            AddGeminiTextTurn(Contents, 'user', '');
            exit;
        end;
        if ContentToken.IsValue() then begin
            AddGeminiTextTurn(Contents, 'user', JsonTokenText(ContentToken));
            exit;
        end;
        if not ContentToken.IsArray() then begin
            AddGeminiTextTurn(Contents, 'user', '');
            exit;
        end;
        foreach PartToken in ContentToken.AsArray() do begin
            if not PartToken.IsObject() then
                continue;
            PartObject := PartToken.AsObject();
            case GetTextProperty(PartObject, 'type') of
                'text':
                    begin
                        Piece := GetTextProperty(PartObject, 'text');
                        if Piece <> '' then begin
                            if Collected <> '' then
                                Collected += ' ';
                            Collected += Piece;
                        end;
                    end;
                'image_url', 'file':
                    AddGeminiInlineDataPart(PartObject, InlineParts);
            end;
        end;
        AddGeminiUserTurn(Contents, InlineParts, Collected);
    end;

    local procedure AddGeminiInlineDataPart(PartObject: JsonObject; var InlineParts: JsonArray)
    var
        InlineData: JsonObject;
        FilePart: JsonObject;
        Source: Text;
        MimeType: Text;
        Data: Text;
    begin
        Source := GeminiDataUri(PartObject);
        if not TrySplitDataUri(Source, MimeType, Data) then
            exit;
        InlineData.Add('mime_type', MimeType);
        InlineData.Add('data', Data);
        FilePart.Add('inline_data', InlineData);
        InlineParts.Add(FilePart);
    end;

    local procedure GeminiDataUri(PartObject: JsonObject): Text
    var
        Token: JsonToken;
        FileToken: JsonToken;
    begin
        if GetTextProperty(PartObject, 'type') = 'image_url' then begin
            if not PartObject.Get('image_url', Token) then
                exit('');
            if Token.IsObject() then
                exit(GetTextProperty(Token.AsObject(), 'url'));
            exit(JsonTokenText(Token));
        end;
        if not PartObject.Get('file', FileToken) then
            exit('');
        if not FileToken.IsObject() then
            exit('');
        exit(GetTextProperty(FileToken.AsObject(), 'file_data'));
    end;

    local procedure TrySplitDataUri(DataUri: Text; var MimeType: Text; var Data: Text): Boolean
    var
        PrefixTok: Label 'data:', Locked = true;
        MarkerTok: Label ';base64,', Locked = true;
        MarkerAt: Integer;
    begin
        MimeType := '';
        Data := '';
        if not DataUri.StartsWith(PrefixTok) then
            exit(false);
        MarkerAt := StrPos(DataUri, MarkerTok);
        if MarkerAt <= StrLen(PrefixTok) then
            exit(false);
        MimeType := CopyStr(DataUri, StrLen(PrefixTok) + 1, MarkerAt - StrLen(PrefixTok) - 1);
        Data := CopyStr(DataUri, MarkerAt + StrLen(MarkerTok));
        exit((MimeType <> '') and (Data <> ''));
    end;

    local procedure AddGeminiUserTurn(var Contents: JsonArray; InlineParts: JsonArray; TextValue: Text)
    var
        Parts: JsonArray;
        Part: JsonObject;
        PartToken: JsonToken;
        Content: JsonObject;
    begin
        foreach PartToken in InlineParts do
            Parts.Add(PartToken);
        Part.Add('text', TextValue);
        Parts.Add(Part);
        Content.Add('role', 'user');
        Content.Add('parts', Parts);
        Contents.Add(Content);
    end;

    local procedure AddGeminiTextTurn(var Contents: JsonArray; Role: Text; TextValue: Text)
    var
        InlineParts: JsonArray;
        Parts: JsonArray;
        Part: JsonObject;
        Content: JsonObject;
    begin
        if Role = 'user' then begin
            AddGeminiUserTurn(Contents, InlineParts, TextValue);
            exit;
        end;
        Part.Add('text', TextValue);
        Parts.Add(Part);
        Content.Add('role', Role);
        Content.Add('parts', Parts);
        Contents.Add(Content);
    end;

    local procedure AddGeminiFunctionCallTurn(MessageObject: JsonObject; var Contents: JsonArray)
    var
        ToolCallsToken: JsonToken;
        CallToken: JsonToken;
        CallObject: JsonObject;
        FunctionToken: JsonToken;
        FunctionObject: JsonObject;
        ArgsObject: JsonObject;
        CallPart: JsonObject;
        FunctionCall: JsonObject;
        Parts: JsonArray;
        Content: JsonObject;
        ArgumentsText: Text;
        TextValue: Text;
    begin
        TextValue := GetTextProperty(MessageObject, 'content');
        if TextValue <> '' then
            AddGeminiTextPart(Parts, TextValue);
        if MessageObject.Get('tool_calls', ToolCallsToken) then
            if ToolCallsToken.IsArray() then
                foreach CallToken in ToolCallsToken.AsArray() do begin
                    if not CallToken.IsObject() then
                        continue;
                    CallObject := CallToken.AsObject();
                    if not CallObject.Get('function', FunctionToken) then
                        continue;
                    if not FunctionToken.IsObject() then
                        continue;
                    FunctionObject := FunctionToken.AsObject();
                    ArgumentsText := GetTextProperty(FunctionObject, 'arguments');
                    Clear(ArgsObject);
                    if not ArgsObject.ReadFrom(ArgumentsText) then
                        Clear(ArgsObject);
                    Clear(FunctionCall);
                    FunctionCall.Add('name', GeminiFunctionName(GetTextProperty(FunctionObject, 'name')));
                    FunctionCall.Add('args', ArgsObject);
                    Clear(CallPart);
                    CallPart.Add('functionCall', FunctionCall);
                    Parts.Add(CallPart);
                end;
        if Parts.Count() = 0 then
            AddGeminiTextPart(Parts, '');
        Content.Add('role', 'model');
        Content.Add('parts', Parts);
        Contents.Add(Content);
    end;

    local procedure AddGeminiTextPart(var Parts: JsonArray; TextValue: Text)
    var
        Part: JsonObject;
    begin
        Part.Add('text', TextValue);
        Parts.Add(Part);
    end;

    local procedure AddGeminiFunctionResponse(MessageObject: JsonObject; Messages: JsonArray; var PendingParts: JsonArray)
    var
        ResponseObject: JsonObject;
        Wrapper: JsonObject;
        Part: JsonObject;
        ContentText: Text;
    begin
        ContentText := GetTextProperty(MessageObject, 'content');
        if not ResponseObject.ReadFrom(ContentText) then begin
            Clear(ResponseObject);
            ResponseObject.Add('result', ContentText);
        end;
        Wrapper.Add('name', GeminiToolName(Messages, GetTextProperty(MessageObject, 'tool_call_id')));
        Wrapper.Add('response', ResponseObject);
        Part.Add('functionResponse', Wrapper);
        PendingParts.Add(Part);
    end;

    local procedure FlushGeminiToolResponses(var PendingParts: JsonArray; var Contents: JsonArray)
    var
        Content: JsonObject;
    begin
        if PendingParts.Count() = 0 then
            exit;
        Content.Add('role', 'user');
        Content.Add('parts', PendingParts);
        Contents.Add(Content);
        Clear(PendingParts);
    end;

    local procedure GeminiToolName(Messages: JsonArray; CallId: Text): Text
    var
        MessageToken: JsonToken;
        MessageObject: JsonObject;
        ToolCallsToken: JsonToken;
        CallToken: JsonToken;
        CallObject: JsonObject;
        FunctionToken: JsonToken;
        Name: Text;
    begin
        if CallId <> '' then
            foreach MessageToken in Messages do begin
                if not MessageToken.IsObject() then
                    continue;
                MessageObject := MessageToken.AsObject();
                if GetTextProperty(MessageObject, 'role') <> 'assistant' then
                    continue;
                if not MessageObject.Get('tool_calls', ToolCallsToken) then
                    continue;
                if not ToolCallsToken.IsArray() then
                    continue;
                foreach CallToken in ToolCallsToken.AsArray() do begin
                    if not CallToken.IsObject() then
                        continue;
                    CallObject := CallToken.AsObject();
                    if GetTextProperty(CallObject, 'id') <> CallId then
                        continue;
                    if not CallObject.Get('function', FunctionToken) then
                        continue;
                    if not FunctionToken.IsObject() then
                        continue;
                    Name := GetTextProperty(FunctionToken.AsObject(), 'name');
                    if Name <> '' then
                        exit(Name);
                end;
            end;
        exit('tool');
    end;

    local procedure GeminiFunctionName(Name: Text): Text
    begin
        if Name = '' then
            exit('tool');
        exit(Name);
    end;

    local procedure GeminiFunctionDeclarations(OpenAITools: JsonArray) Tools: JsonArray
    var
        ToolToken: JsonToken;
        ToolObject: JsonObject;
        FunctionToken: JsonToken;
        Declaration: JsonObject;
        Declarations: JsonArray;
        Wrapper: JsonObject;
    begin
        foreach ToolToken in OpenAITools do begin
            if not ToolToken.IsObject() then
                continue;
            ToolObject := ToolToken.AsObject();
            if GetTextProperty(ToolObject, 'type') <> 'function' then
                continue;
            if not ToolObject.Get('function', FunctionToken) then
                continue;
            if not FunctionToken.IsObject() then
                continue;
            Clear(Declaration);
            CopyGeminiFunctionDeclaration(FunctionToken.AsObject(), Declaration);
            Declarations.Add(Declaration);
        end;
        if Declarations.Count() = 0 then
            exit;
        Wrapper.Add('functionDeclarations', Declarations);
        Tools.Add(Wrapper);
    end;

    local procedure CopyGeminiFunctionDeclaration(FunctionObject: JsonObject; var Declaration: JsonObject)
    var
        SchemaToken: JsonToken;
    begin
        Declaration.Add('name', GeminiFunctionName(GetTextProperty(FunctionObject, 'name')));
        Declaration.Add('description', GetTextProperty(FunctionObject, 'description'));
        if FunctionObject.Get('parameters', SchemaToken) then
            Declaration.Add('parameters', SchemaToken);
    end;

    [NonDebuggable]
    local procedure MapGeminiResponse(var ApiClient: Codeunit "LangModel API Client ori"; ApiKey: SecretText; TimeoutMs: Integer; var Messages: JsonArray; OpenAITools: JsonArray; Model: Text; MaxTokens: Integer; ExtraRequestFields: JsonObject; Response: JsonObject): Text
    var
        FirstCandidate: JsonToken;
        ContentToken: JsonToken;
        PartsToken: JsonToken;
        PartToken: JsonToken;
        PartObject: JsonObject;
        CallToken: JsonToken;
        Candidate: JsonObject;
        Usage: JsonObject;
        AssistantMessage: JsonObject;
        ToolCalls: JsonArray;
        Reply: Text;
        Piece: Text;
        FinishReason: Text;
        CallIndex: Integer;
    begin
        if ProviderBaseHasError(Response) or Response.Contains('providerStatus') then begin
            Response.WriteTo(Reply);
            exit(Reply);
        end;
        if not TryFirstGeminiCandidate(Response, FirstCandidate) then
            exit(BuildErrorResponse('Empty response from AI model.'));
        Candidate := FirstCandidate.AsObject();
        FinishReason := MapGeminiFinishReason(FirstGeminiText(Candidate, 'finishReason', 'finish_reason'));
        ReadGeminiUsage(Response, Usage);
        if not Candidate.Get('content', ContentToken) then
            exit(BuildSuccessResponse('', Usage, FinishReason));
        if not ContentToken.IsObject() then
            exit(BuildSuccessResponse('', Usage, FinishReason));
        if ContentToken.AsObject().Get('parts', PartsToken) then
            if PartsToken.IsArray() then
                foreach PartToken in PartsToken.AsArray() do begin
                    if not PartToken.IsObject() then
                        continue;
                    PartObject := PartToken.AsObject();
                    if TryGeminiFunctionCall(PartObject, CallToken) then begin
                        CallIndex += 1;
                        ToolCalls.Add(GeminiOpenAIToolCall(PartObject, CallToken.AsObject(), CallIndex));
                    end else begin
                        Piece := GetTextProperty(PartObject, 'text');
                        if Piece <> '' then
                            Reply += Piece;
                    end;
                end;
        if ToolCalls.Count() > 0 then begin
            AssistantMessage.Add('role', 'assistant');
            AssistantMessage.Add('content', Reply);
            AssistantMessage.Add('tool_calls', ToolCalls);
            Messages.Add(AssistantMessage);
            exit(BuildToolCallsResponse(ToolCalls, Messages, Model, Usage, ExtraRequestFields));
        end;
        Clear(AssistantMessage);
        AssistantMessage.Add('role', 'assistant');
        AssistantMessage.Add('content', Reply);
        Messages.Add(AssistantMessage);
        if not HasAllowedTools and TurnGuard.NeedsFigureCheck(Messages, Reply) then begin
            AddUserMessage(Messages, TurnGuard.GetVerifyFiguresPrompt());
            exit(CallGeminiGenerateContent(ApiClient, ApiKey, TimeoutMs, Messages, OpenAITools, Model, MaxTokens, ExtraRequestFields));
        end;
        exit(BuildSuccessResponse(Reply, Usage, FinishReason));
    end;

    local procedure TryFirstGeminiCandidate(Response: JsonObject; var FirstCandidate: JsonToken): Boolean
    var
        CandidatesToken: JsonToken;
    begin
        if not Response.Get('candidates', CandidatesToken) then
            exit(false);
        if not CandidatesToken.IsArray() then
            exit(false);
        if CandidatesToken.AsArray().Count() = 0 then
            exit(false);
        CandidatesToken.AsArray().Get(0, FirstCandidate);
        exit(FirstCandidate.IsObject());
    end;

    local procedure TryGeminiFunctionCall(PartObject: JsonObject; var CallToken: JsonToken): Boolean
    begin
        if PartObject.Get('functionCall', CallToken) then
            if CallToken.IsObject() then
                exit(true);
        if PartObject.Get('function_call', CallToken) then
            exit(CallToken.IsObject());
        exit(false);
    end;

    local procedure GeminiOpenAIToolCall(PartObject: JsonObject; CallObject: JsonObject; CallIndex: Integer) ToolCall: JsonObject
    var
        FunctionObject: JsonObject;
        ArgsToken: JsonToken;
        CallId: Text;
        ArgumentsText: Text;
        FoundArgs: Boolean;
        CallIdTok: Label 'call_%1', Locked = true;
    begin
        CallId := GetTextProperty(PartObject, 'id');
        if CallId = '' then
            CallId := GetTextProperty(CallObject, 'id');
        if CallId = '' then
            CallId := StrSubstNo(CallIdTok, Format(CallIndex, 0, 9));
        FoundArgs := CallObject.Get('args', ArgsToken);
        if not FoundArgs then
            FoundArgs := CallObject.Get('arguments', ArgsToken);
        ArgumentsText := '{}';
        if FoundArgs then
            ArgumentsText := GeminiArgumentsText(ArgsToken);
        if ArgumentsText = '' then
            ArgumentsText := '{}';
        FunctionObject.Add('name', GeminiFunctionName(GetTextProperty(CallObject, 'name')));
        FunctionObject.Add('arguments', ArgumentsText);
        ToolCall.Add('id', CallId);
        ToolCall.Add('type', 'function');
        ToolCall.Add('function', FunctionObject);
    end;

    local procedure GeminiArgumentsText(ArgsToken: JsonToken): Text
    var
        ArgsText: Text;
    begin
        if ArgsToken.IsObject() then begin
            ArgsToken.AsObject().WriteTo(ArgsText);
            exit(ArgsText);
        end;
        if ArgsToken.IsValue() then
            exit(JsonTokenText(ArgsToken));
        exit('{}');
    end;

    local procedure FirstGeminiText(Source: JsonObject; FirstName: Text; SecondName: Text): Text
    var
        Value: Text;
    begin
        Value := GetTextProperty(Source, FirstName);
        if Value <> '' then
            exit(Value);
        exit(GetTextProperty(Source, SecondName));
    end;

    local procedure ReadGeminiUsage(Response: JsonObject; var Usage: JsonObject)
    var
        Meta: JsonObject;
        PromptTokens: Integer;
        CompletionTokens: Integer;
    begin
        if not TryGeminiUsageObject(Response, Meta) then
            exit;
        PromptTokens := FirstGeminiInteger(Meta, 'promptTokenCount', 'prompt_token_count');
        CompletionTokens := FirstGeminiInteger(Meta, 'candidatesTokenCount', 'candidates_token_count');
        if PromptTokens <> 0 then
            Usage.Add('prompt_tokens', PromptTokens);
        if CompletionTokens <> 0 then
            Usage.Add('completion_tokens', CompletionTokens);
    end;

    local procedure TryGeminiUsageObject(Response: JsonObject; var Meta: JsonObject): Boolean
    var
        Token: JsonToken;
    begin
        if Response.Get('usageMetadata', Token) then
            if Token.IsObject() then begin
                Meta := Token.AsObject();
                exit(true);
            end;
        if Response.Get('usage_metadata', Token) then
            if Token.IsObject() then begin
                Meta := Token.AsObject();
                exit(true);
            end;
        exit(false);
    end;

    local procedure FirstGeminiInteger(Source: JsonObject; FirstName: Text; SecondName: Text): Integer
    var
        Value: Integer;
    begin
        if TryReadJsonInteger(Source, FirstName, Value) then
            if Value <> 0 then
                exit(Value);
        if TryReadJsonInteger(Source, SecondName, Value) then
            exit(Value);
        exit(0);
    end;

    [TryFunction]
    local procedure TryReadJsonInteger(Source: JsonObject; Name: Text; var Value: Integer)
    var
        Token: JsonToken;
    begin
        Source.Get(Name, Token);
        Value := Token.AsValue().AsInteger();
    end;

    local procedure MapGeminiFinishReason(Raw: Text): Text
    begin
        case UpperCase(Raw) of
            'STOP':
                exit('stop');
            'MAX_TOKENS':
                exit('length');
            'SAFETY':
                exit('content_filter');
        end;
        exit(LowerCase(Raw));
    end;

    local procedure JsonTokenText(Token: JsonToken): Text
    begin
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;
}
