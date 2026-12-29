namespace Origo.Bifrost.LanguageModels;
using Microsoft.Utilities;
using Origo.Bifrost;

/// <summary>
/// Azure OpenAI provider implementation using api-key header authentication.
/// </summary>
codeunit 10035414 "Azure OAI LangModel Prov. ori" implements "Bifrost LangModel Provider ori"
{
    Access = Internal;

    var
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        AuthHeaderNameTok: Label 'api-key', Locked = true;
        ProviderNameTok: Label 'Azure OpenAI', Locked = true;
        ApiKeyLabelLbl: Label 'API Key', Comment = 'is-IS=API-lykill';
        ApiKeyInstructionLbl: Label 'Enter your Azure OpenAI deployment API key.', Comment = 'is-IS=Sláðu inn API-lykil Azure OpenAI-uppsetningarinnar þinnar.';
        ApiKeyDocsUrlTok: Label 'https://portal.azure.com', Locked = true;
        ApiKeyDocsLinkTextLbl: Label 'Azure Portal', Comment = 'is-IS=Azure Portal';
        ServiceKeyDescLbl: Label 'Shared keys are used by all users in this company who do not have a personal key.', Comment = 'is-IS=Sameiginlegir lyklar eru notaðir af öllum notendum í þessu fyrirtæki sem hafa ekki persónulegan lykil.';
        ApiVersionTok: Label '2024-12-01-preview', Locked = true;
        ChatPathTok: Label '/openai/deployments/%1/chat/completions?api-version=%2', Locked = true;

    /// <summary>
    /// Dispatches the requested operation to the Azure OpenAI provider and writes results to the temporary argument.
    /// </summary>
    procedure Execute(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        Usage: Codeunit "LLM Usage Recorder ori";
        ProcType: Enum "Bifrost Chat Proc. Type ori";
    begin
        ProcType := Argument."Procedure Type";
        if ProcType in [ProcType::SendChatMessage, ProcType::CompletePrompt, ProcType::ContinueWithToolResults] then begin
            Usage.BeginScope();
            Usage.SetContext(Argument);
        end;
        case ProcType of
            ProcType::IsConfigured:
                Argument."Result Boolean" := CheckIsConfigured(Argument);
            ProcType::BuildConfigJson:
                Argument.SetResultText(DoBuildConfigJson(Argument));
            ProcType::SendChatMessage:
                Argument.SetResultText(DoSendChatMessage(Argument));
            ProcType::CompletePrompt:
                Argument.SetResultText(DoCompletePrompt(Argument));
            ProcType::ContinueWithToolResults:
                Argument.SetResultText(DoContinueWithToolResults(Argument));
            ProcType::GetAvailableModels:
                Argument."Result Boolean" := DoGetAvailableModels(Argument);
            ProcType::TestConnection:
                Argument."Result Boolean" := DoTestConnection(Argument);
            ProcType::GetTokenUsage:
                DoGetTokenUsage(Argument);
            ProcType::GetProviderName:
                Argument.SetResultText(ProviderNameTok);
            ProcType::RequiresApiKey:
                Argument."Result Boolean" := true;
            ProcType::GetApiKeyLabel:
                Argument.SetResultText(ApiKeyLabelLbl);
            ProcType::GetApiKeyInstruction:
                Argument.SetResultText(ApiKeyInstructionLbl);
            ProcType::GetApiKeyPlaceholder:
                Argument.SetResultText('');
            ProcType::GetApiKeyDocsUrl:
                Argument.SetResultText(ApiKeyDocsUrlTok);
            ProcType::GetApiKeyDocsLinkText:
                Argument.SetResultText(ApiKeyDocsLinkTextLbl);
            ProcType::GetServiceKeyDescription:
                Argument.SetResultText(ServiceKeyDescLbl);
            ProcType::HasServiceKeyPermission:
                Argument."Result Boolean" := ProviderBase.HasServiceKeyPermission();
            ProcType::GetMaxToolCount:
                Argument."Result Integer" := 0;
            ProcType::SupportsSplitToolExecution:
                Argument."Result Boolean" := true;
            ProcType::SupportsModelSelection:
                Argument."Result Boolean" := true;
            ProcType::SupportsToolCalling:
                Argument."Result Boolean" := true;
            ProcType::HasExternalEndpoint:
                Argument."Result Boolean" := true;
            ProcType::RequiresChatPath,
            ProcType::RequiresModelsPath:
                Argument."Result Boolean" := true;
            ProcType::GetDefaultBaseUrl:
                Argument.SetResultText('');
            ProcType::GetDefaultModel:
                Argument.SetResultText('');
            ProcType::GetDefaultTimeoutSeconds:
                Argument."Result Integer" := 120;
            ProcType::GetDefaultMaxTokens:
                Argument."Result Integer" := 16384;
            ProcType::GetDefaultContextTokens:
                Argument."Result Integer" := 128000;
            ProcType::GetDefaultSkillUrl:
                Argument.SetResultText('');
            ProcType::GetDefaultSkillText:
                Argument.SetResultText('');
        end;
        if ProcType in [ProcType::SendChatMessage, ProcType::CompletePrompt, ProcType::ContinueWithToolResults] then
            Usage.EndScope();
    end;

    local procedure CheckIsConfigured(var Argument: Record "Bifrost Chat Argument ori" temporary): Boolean
    begin
        exit(ProviderBase.IsConfigured(Argument, ''));
    end;

    [NonDebuggable]
    local procedure DoBuildConfigJson(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        ConfigJson: JsonObject;
        ConfigText: Text;
    begin
        ProviderBase.EnsureHttpClientAllowed();
        ConfigJson.Add('provider', ProviderNameTok);
        ConfigJson.Add('apiKey', Argument.GetApiKeyIndicator());
        ConfigJson.Add('model', ProviderBase.GetModel(Argument, ''));
        ConfigJson.Add('baseUrl', ProviderBase.GetBaseUrl(Argument, ''));
        ConfigJson.Add('timeoutMs', ProviderBase.GetTimeoutMs(Argument, 120000));
        ConfigJson.Add('maxTokens', ProviderBase.GetMaxTokens(Argument, 16384));
        ConfigJson.WriteTo(ConfigText);
        exit(ConfigText);
    end;

    local procedure DoSendChatMessage(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        LangModelChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        SetAzureChatPath(Argument);
        exit(LangModelChatProxy.SendChatMessage(Argument, Argument.GetPayload(), AuthHeaderNameTok));
    end;

    [NonDebuggable]
    local procedure DoCompletePrompt(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        ApiClient: Codeunit "LangModel API Client ori";
        FileHandling: Codeunit "LangModel File Handling ori";
        PayloadObject: JsonObject;
        Messages: JsonArray;
        SystemMsg: JsonObject;
        Response: JsonObject;
        ResponseObj: JsonObject;
        SystemPrompt: Text;
        ResultText: Text;
    begin
        if not PayloadObject.ReadFrom(Argument.GetPayload()) then
            exit(BuildErrorJson('Invalid payload JSON.'));

        if not FileHandling.AcceptFiles(PayloadObject, ResultText) then
            exit(ResultText);

        SystemPrompt := GetJsonText(PayloadObject, 'systemPrompt');
        if SystemPrompt <> '' then begin
            SystemMsg.Add('role', 'system');
            SystemMsg.Add('content', SystemPrompt);
            Messages.Add(SystemMsg);
        end;
        AppendPayloadMessages(PayloadObject, Messages);

        Response := PostPrompt(Argument, PayloadObject, Messages);
        if Response.Contains('error') then begin
            Response.WriteTo(ResultText);
            exit(ResultText);
        end;

        ResponseObj.Add('reply', ApiClient.ExtractText(Response));
        ResponseObj.WriteTo(ResultText);
        exit(ResultText);
    end;

    /// <summary>
    /// Sends one prompt to the address a chat uses: the Responses API when the stored path or Base URL ends in /responses,
    /// otherwise chat completions. Shared by CompletePrompt and TestConnection, so the test calls what a prompt calls.
    /// </summary>
    [NonDebuggable]
    local procedure PostPrompt(var Argument: Record "Bifrost Chat Argument ori" temporary; PayloadObject: JsonObject; Messages: JsonArray): JsonObject
    var
        LangModelChatProxy: Codeunit "LangModel Chat Proxy ori";
        ApiClient: Codeunit "LangModel API Client ori";
        RequestBody: JsonObject;
        Input: JsonArray;
        ChatUrl: Text;
    begin
        RequestBody.Add('model', ProviderBase.GetModel(Argument, ''));
        SetAzureChatPath(Argument);
        if LangModelChatProxy.UsesResponsesApi(Argument) then begin
            RequestBody.Add('max_output_tokens', ProviderBase.GetMaxTokens(Argument, 16384));
            LangModelChatProxy.BuildCompletionResponsesInput(PayloadObject, Messages, Input);
            RequestBody.Add('input', Input);
            ChatUrl := LangModelChatProxy.GetResponsesUrl(Argument);
        end else begin
            ProviderBase.AttachCompletionFilesToMessages(PayloadObject, Messages);
            RequestBody.Add('max_completion_tokens', ProviderBase.GetMaxTokens(Argument, 16384));
            RequestBody.Add('messages', Messages);
            ChatUrl := ProviderBase.JoinEndpointUrl(ProviderBase.GetBaseUrl(Argument, ''), Argument."Chat Path");
        end;
        exit(ApiClient.SendPromptToEndpoint(ChatUrl, AuthHeaderNameTok, Argument.GetApiKey(),
            ProviderBase.GetTimeoutMs(Argument, 120000), RequestBody));
    end;

    local procedure AppendPayloadMessages(PayloadObject: JsonObject; var Messages: JsonArray)
    var
        MessagesToken: JsonToken;
        MessageToken: JsonToken;
    begin
        if not PayloadObject.Get('messages', MessagesToken) then
            exit;
        if not MessagesToken.IsArray() then
            exit;
        foreach MessageToken in MessagesToken.AsArray() do
            Messages.Add(MessageToken);
    end;

    local procedure BuildErrorJson(ErrorMessage: Text): Text
    var
        ErrorObj: JsonObject;
        Result: Text;
    begin
        ErrorObj.Add('error', ErrorMessage);
        ErrorObj.WriteTo(Result);
        exit(Result);
    end;

    local procedure DoContinueWithToolResults(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    var
        LangModelChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        SetAzureChatPath(Argument);
        exit(LangModelChatProxy.ContinueWithToolResults(Argument, Argument.GetConversationState(), Argument.GetToolResults(), AuthHeaderNameTok));
    end;

    /// <summary>
    /// Sends the smallest prompt to the address a chat uses (#226): one fixed user message, once. Passed means a 2xx answer with a
    /// JSON object and no error; the reply is not read. It is deliberately outside the usage scope in Execute, so no usage row is saved.
    /// </summary>
    [NonDebuggable]
    local procedure DoTestConnection(var Argument: Record "Bifrost Chat Argument ori" temporary): Boolean
    var
        NoKeyErr: Label 'No API key configured. Enter a personal or shared API key.', Comment = 'is-IS=Enginn API-lykill stilltur. Sláðu inn persónulegan eða sameiginlegan API-lykil.';
        NoBaseUrlErr: Label 'No Base URL configured for this language model. Set the Azure OpenAI endpoint URL.', Comment = 'is-IS=Engin grunnslóð stillt fyrir þetta mállíkan. Stilltu Azure OpenAI-endapunktsslóðina.';
        NoModelErr: Label 'No model configured for this language model. Enter the name of the deployment in Model.', Comment = 'is-IS=Ekkert líkan stillt fyrir þetta mállíkan. Sláðu inn heiti uppsetningarinnar í reitinn Líkan.';
        TestMessageTok: Label 'Hello', Locked = true;
        PayloadObject: JsonObject;
        UserMessage: JsonObject;
        Response: JsonObject;
        Messages: JsonArray;
    begin
        if not Argument.HasApiKey() then begin
            Argument.SetErrorMessage(NoKeyErr);
            exit(false);
        end;
        if not ProviderBase.IsConfigured(Argument, '') then begin
            Argument.SetErrorMessage(NoBaseUrlErr);
            exit(false);
        end;
        if (ProviderBase.GetModel(Argument, '') = '') and RequestNeedsModel(Argument) then begin
            Argument.SetErrorMessage(NoModelErr);
            exit(false);
        end;

        UserMessage.Add('role', 'user');
        UserMessage.Add('content', TestMessageTok);
        Messages.Add(UserMessage);
        Response := PostPrompt(Argument, PayloadObject, Messages);
        if not Response.Contains('error') then
            exit(true);
        Argument.SetErrorMessage(GetTestFailureText(Response));
        exit(false);
    end;

    /// <summary>A full chat completions path without %1 already names the deployment; every other address needs Model.</summary>
    local procedure RequestNeedsModel(var Argument: Record "Bifrost Chat Argument ori" temporary): Boolean
    var
        LangModelChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        if (Argument."Chat Path" = '') or Argument."Chat Path".Contains('%1') then
            exit(true);
        exit(LangModelChatProxy.UsesResponsesApi(Argument));
    end;

    /// <summary>
    /// Says what to check after a failed test. Response is the classified and redacted answer of SendPromptToEndpoint, so it holds
    /// no key and no provider text for credit, rate limit and access failures (#215).
    /// </summary>
    local procedure GetTestFailureText(Response: JsonObject): Text
    var
        StatusTxt: Label 'The provider answered with HTTP status %1. %2', Comment = '%1 = HTTP status code, %2 = what to check, is-IS=Veitandinn svaraði með HTTP-stöðu %1. %2';
        StatusReasonTxt: Label 'The provider answered with HTTP status %1. Provider reason: %2. %3', Comment = '%1 = HTTP status code, %2 = redacted provider reason, %3 = what to check, is-IS=Veitandinn svaraði með HTTP-stöðu %1. Ástæða veitanda: %2. %3';
        AccessTxt: Label 'Check the API key and that it belongs to the Azure OpenAI resource in Base URL.', Comment = 'is-IS=Athugaðu API-lykilinn og hvort hann tilheyri Azure OpenAI-tilfanginu í reitnum Grunnslóð.';
        NotFoundTxt: Label 'Check Base URL, the name of the deployment in Model, and Chat Path.', Comment = 'is-IS=Athugaðu reitinn Grunnslóð, heiti uppsetningarinnar í reitnum Líkan og reitinn Spjallslóð.';
        RateLimitTxt: Label 'The rate limit or quota is reached. Wait and try again, or check the limits of the deployment.', Comment = 'is-IS=Hraðatakmörkun eða kvóta er náð. Bíddu og reyndu aftur, eða athugaðu takmarkanir uppsetningarinnar.';
        NoAnswerTxt: Label 'The provider did not answer. Check Base URL, the network and Timeout Seconds.', Comment = 'is-IS=Veitandinn svaraði ekki. Athugaðu reitinn Grunnslóð, netið og reitinn Tímamörk (sekúndur).';
        HttpStatus: Integer;
    begin
        if Response.GetBoolean('httpBlocked') then
            exit(ProviderBase.GetHttpBlockedNextStep());
        HttpStatus := Response.GetInteger('providerStatus');
        if HttpStatus = 0 then
            exit(NoAnswerTxt);
        if ProviderBase.IsAccountCreditFailure(Response) then
            exit(StrSubstNo(StatusTxt, HttpStatus, ProviderBase.GetAccountCreditText(ProviderNameTok)));
        case HttpStatus of
            401, 403:
                exit(StrSubstNo(StatusTxt, HttpStatus, AccessTxt));
            404:
                exit(StrSubstNo(StatusTxt, HttpStatus, NotFoundTxt));
            429:
                exit(StrSubstNo(StatusTxt, HttpStatus, RateLimitTxt));
        end;
        if Response.Contains('providerReason') then
            exit(StrSubstNo(StatusReasonTxt, HttpStatus, Response.GetText('providerReason'), ProviderBase.GetPromptSetupNextStep()));
        exit(StrSubstNo(StatusTxt, HttpStatus, ProviderBase.GetPromptSetupNextStep()));
    end;

    local procedure DoGetTokenUsage(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        InTokens: Integer;
        OutTokens: Integer;
    begin
        ProviderBase.ParseTokenUsage(Argument.GetPayload(), InTokens, OutTokens);
        Argument."Input Tokens" := InTokens;
        Argument."Output Tokens" := OutTokens;
    end;

    /// <summary>
    /// Resolves Argument."Chat Path" for Azure OpenAI: blank uses the default
    /// deployments/%1/chat/completions template; otherwise substitutes Model and
    /// ApiVersionTok into the configured %1/%2 template.
    /// </summary>
    procedure SetAzureChatPath(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        LangModelChatProxy: Codeunit "LangModel Chat Proxy ori";
    begin
        // #181: a Base URL that itself ends in /responses with a blank Chat Path stays on the Responses API.
        if (Argument."Chat Path" = '') and LangModelChatProxy.IsResponsesPath(ProviderBase.GetBaseUrl(Argument, '')) then
            exit;
        if Argument."Chat Path" = '' then
            Argument."Chat Path" := StrSubstNo(ChatPathTok, ProviderBase.GetModel(Argument, ''), ApiVersionTok)
        else
            Argument."Chat Path" := StrSubstNo(Argument."Chat Path", ProviderBase.GetModel(Argument, ''), ApiVersionTok);
    end;

    /// <summary>
    /// Builds the configured Azure models endpoint without changing the stored path or base URL.
    /// </summary>
    procedure GetModelsUrl(var Argument: Record "Bifrost Chat Argument ori" temporary): Text
    begin
        exit(ProviderBase.JoinEndpointUrl(ProviderBase.GetBaseUrl(Argument, ''), Argument."Models Path"));
    end;

    local procedure DoGetAvailableModels(var Argument: Record "Bifrost Chat Argument ori" temporary): Boolean
    var
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        ApiClient: Codeunit "LangModel API Client ori";
        ModelsArray: JsonArray;
        ModelToken: JsonToken;
        ModelObject: JsonObject;
        ModelsUrl: Text;
        IdValue: Text;
        EntryNo: Integer;
    begin
        if Argument."Models Path" = '' then
            exit(false);

        ModelsUrl := GetModelsUrl(Argument);
        ModelsArray := ApiClient.ListModelsFromEndpoint(ModelsUrl, AuthHeaderNameTok, Argument.GetApiKey());

        foreach ModelToken in ModelsArray do begin
            ModelObject := ModelToken.AsObject();
            IdValue := GetJsonText(ModelObject, 'id');
            if IdValue <> '' then begin
                EntryNo += 1;
                TempNameValueBuffer.Init();
                TempNameValueBuffer.ID := EntryNo;
                TempNameValueBuffer.Name := CopyStr(IdValue, 1, MaxStrLen(TempNameValueBuffer.Name));
                TempNameValueBuffer.Value := CopyStr(IdValue, 1, MaxStrLen(TempNameValueBuffer.Value));
                TempNameValueBuffer.Insert();
            end;
        end;
        Argument.SetModels(TempNameValueBuffer);
        exit(EntryNo > 0);
    end;

    local procedure GetJsonText(JObject: JsonObject; PropertyName: Text): Text
    var
        JToken: JsonToken;
    begin
        if JObject.Get(PropertyName, JToken) then
            if JToken.IsValue() then
                exit(JToken.AsValue().AsText());
    end;
}
