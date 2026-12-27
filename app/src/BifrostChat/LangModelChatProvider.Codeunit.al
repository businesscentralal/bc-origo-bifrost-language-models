namespace Origo.Bifrost.LanguageModels;
using Microsoft.Utilities;

using Origo.Bifrost;

/// <summary>
/// Bifrost Foundation "Chat Provider ori" implementation for Language Models. Resolves the active
/// provider from the user's assigned Bifrost Language Model and delegates through the
/// "Bifrost LangModel Provider ori" interface. A blank Language Model Code disables Bifrost Chat.
/// Registered on "Chat Provider Type ori" as LanguageModels; see "Copilot Install ori" for how
/// "Setup ori"."Chat Provider Type" is claimed on install.
/// </summary>
codeunit 10035382 "LangModel Chat Provider ori" implements "Chat Provider ori"
{
    Access = Public;

    // API and Read hold only an indirect grant on Foundation "User Setup ori". This promotes that
    // grant to direct while this codeunit runs, so the headless ask loop can read the assigned
    // language model and system prompt. It does not add tabledata to any permission set (#110).
    // Request Debug Mode stays on "Setup ori".GetRequestDebugMode, which carries its own inherent read.
    Permissions = tabledata "User Setup ori" = R;

    /// <summary>
    /// Opens Foundation's chat focus with the caller's current record and caption in this session.
    /// </summary>
    /// <param name="TableId">The table number declared by the original page action; legacy mappings are preserved.</param>
    /// <param name="RecordSystemId">The current record's SystemId.</param>
    /// <param name="DataCaption">The caption formatted by the original page.</param>
    internal procedure OpenRecordChat(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    var
        BifrostChatFocus: Page "Chat Focus ori";
    begin
        BifrostChatFocus.SetRecordContext(TableId, RecordSystemId, DataCaption);
        OnAfterSetRecordContext(TableId, RecordSystemId, DataCaption);
        BifrostChatFocus.Run();
    end;

    /// <summary>
    /// Observes the arguments after Foundation's context setter returns and before the real focus opens.
    /// Does not expose Foundation's private state or rendered caption; parameters cannot alter the call.
    /// </summary>
    /// <param name="TableId">The table number passed to Foundation's setter.</param>
    /// <param name="RecordSystemId">The record identity passed to Foundation's setter.</param>
    /// <param name="DataCaption">The caption passed to Foundation's setter.</param>
    [InternalEvent(false, false)]
    local procedure OnAfterSetRecordContext(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
    end;

    /// <summary>
    /// Reports whether the current user resolves to a language model whose provider is configured.
    /// </summary>
    procedure IsConfigured(): Boolean
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit(false);
        Provider := BifrostLanguageModel."Chat Provider";
        BuildArgument(BifrostLanguageModel, TempArgument);
        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::IsConfigured);
        exit(TempArgument."Result Boolean");
    end;

    /// <summary>
    /// Returns whether the current user has a language model through user setup, the assigned group or the default group.
    /// </summary>
    procedure HasLanguageModelAssignment(): Boolean
    var
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
    begin
        exit(Resolver.ResolveForCurrentUser(Source) <> '');
    end;

    /// <summary>
    /// Resolves the chat provider from the user's language model, the default language model, or None.
    /// </summary>
    procedure GetLangModelProvider() Provider: Interface "Bifrost LangModel Provider ori"
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        exit(GetLangModelProviderWithModel(BifrostLanguageModel));
    end;

    /// <summary>
    /// Resolves the provider for an explicit language model code, falling back to the user's default.
    /// </summary>
    procedure GetLangModelProvider(RoleCode: Code[20]) Provider: Interface "Bifrost LangModel Provider ori"
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        if RoleCode <> '' then begin
            BifrostLanguageModel.SetLoadFields("Chat Provider");
            if BifrostLanguageModel.Get(RoleCode) then begin
                Provider := BifrostLanguageModel."Chat Provider";
                exit;
            end;
        end;
        exit(GetLangModelProviderWithModel(BifrostLanguageModel));
    end;

    /// <summary>
    /// Resolves the provider and returns the resolved role record.
    /// Keeps the Default-model fallback for LLM.Prompt.Complete. Bifrost Chat does not use it.
    /// </summary>
    procedure GetLangModelProviderWithModel(var ResolvedRole: Record "Bifrost Language Model ori") Provider: Interface "Bifrost LangModel Provider ori"
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        if ResolveChatLanguageModel(ResolvedRole) then begin
            Provider := ResolvedRole."Chat Provider";
            exit;
        end;

        // LLM.Prompt.Complete only. Bifrost Chat stops in ResolveChatLanguageModel.
        BifrostLanguageModel.SetRange(Default, true);
        BifrostLanguageModel.ReadIsolation := IsolationLevel::ReadCommitted;
        if BifrostLanguageModel.FindFirst() then begin
            ResolvedRole := BifrostLanguageModel;
            Provider := BifrostLanguageModel."Chat Provider";
            exit;
        end;

        Provider := Enum::"Bifrost LangModel Prov. ori"::None;
    end;

    /// <summary>
    /// Builds the JSON configuration the chat control add-in needs to initialize.
    /// </summary>
    [NonDebuggable]
    procedure BuildConfigJson(): Text
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        Provider: Interface "Bifrost LangModel Provider ori";
        ConfigObject: JsonObject;
        ConfigText: Text;
        RoleSkill: Text;
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            Provider := Enum::"Bifrost LangModel Prov. ori"::None
        else
            Provider := BifrostLanguageModel."Chat Provider";
        BuildArgument(BifrostLanguageModel, TempArgument);
        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::BuildConfigJson);
        ConfigText := TempArgument.GetResultText();
        if ConfigObject.ReadFrom(ConfigText) then begin
            SetJsonProperty(ConfigObject, 'debug', GetRequestDebugMode());
            SetJsonProperty(ConfigObject, 'hasServiceKey', LangModelSecrets.HasServiceKey(BifrostLanguageModel.Code));
            SetJsonProperty(ConfigObject, 'canManageServiceKey', GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::HasServiceKeyPermission));
            SetJsonProperty(ConfigObject, 'requiresApiKey', GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::RequiresApiKey));
            SetJsonProperty(ConfigObject, 'apiKeyLabel', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyLabel));
            SetJsonProperty(ConfigObject, 'apiKeyInstruction', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyInstruction));
            SetJsonProperty(ConfigObject, 'apiKeyPlaceholder', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyPlaceholder));
            SetJsonProperty(ConfigObject, 'apiKeyDocsUrl', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyDocsUrl));
            SetJsonProperty(ConfigObject, 'apiKeyDocsLinkText', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyDocsLinkText));
            SetJsonProperty(ConfigObject, 'serviceKeyDescription', GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetServiceKeyDescription));
            SetJsonProperty(ConfigObject, 'supportsToolLoop', GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::SupportsSplitToolExecution));
            AddChatLabels(ConfigObject);

            if BifrostLanguageModel.Code <> '' then begin
                RoleSkill := BifrostLanguageModel.GetSkill();
                if RoleSkill <> '' then
                    SetJsonProperty(ConfigObject, 'contextSkill', RoleSkill);
            end;

            ConfigObject.WriteTo(ConfigText);
        end;
        exit(ConfigText);
    end;

    [NonDebuggable]
    local procedure GetRequestDebugMode() RequestDebugMode: Boolean
    var
        BifrostSetup: Record "Setup ori";
    begin
        RequestDebugMode := BifrostSetup.GetRequestDebugMode();
        OnAfterReadRequestDebugMode(RequestDebugMode);
    end;

    [InternalEvent(false, false)]
    local procedure OnAfterReadRequestDebugMode(var RequestDebugMode: Boolean)
    begin
    end;

    /// <summary>
    /// Stores the current user's personal API key for the active language model in the
    /// Bifrost secret store, or removes it when the key is blank.
    /// </summary>
    /// <param name="ApiKey">The API key text entered by the user.</param>
    [NonDebuggable]
    procedure SaveApiKey(ApiKey: Text)
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        LangModelSecrets: Codeunit "LangModel Secrets ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit;
        if ApiKey = '' then
            LangModelSecrets.ClearUserKey(BifrostLanguageModel.Code)
        else
            LangModelSecrets.SetUserKey(BifrostLanguageModel.Code, ApiKey);
    end;

    /// <summary>
    /// Stores the shared (service) API key of the active language model in the Bifrost secret
    /// store, or removes it when the key is blank. Requires the BIFROST ChatSvc ori permission set.
    /// </summary>
    /// <param name="ApiKey">The API key text entered by the administrator.</param>
    [NonDebuggable]
    procedure SaveServiceApiKey(ApiKey: Text)
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        LangModelSecrets: Codeunit "LangModel Secrets ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit;
        if ApiKey = '' then
            LangModelSecrets.ClearServiceKey(BifrostLanguageModel.Code)
        else
            LangModelSecrets.SetServiceKey(BifrostLanguageModel.Code, ApiKey);
    end;

    /// <summary>
    /// Delegates to the current provider's SendChatMessage.
    /// </summary>
    /// <param name="PayloadJson">JSON payload produced by the chat control.</param>
    /// <returns>JSON response text to forward back to the control.</returns>
    [NonDebuggable]
    procedure SendChatMessage(PayloadJson: Text): Text
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        Usage: Codeunit "LLM Usage Recorder ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit(ChatNotEnabledResponse());
        Provider := BifrostLanguageModel."Chat Provider";
        BuildArgument(BifrostLanguageModel, TempArgument);
        TempArgument.SetPayload(PayloadJson);
        Usage.BeginScope();
        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::SendChatMessage);
        // After the provider call: the stamp is a write, and Bootstrap runs message types through Codeunit.Run.
        Usage.EndScope();
        LangModelSecrets.MarkApiKeyUsed(BifrostLanguageModel.Code);
        exit(ProviderBase.ApplyAccountFailureText(TempArgument.GetResultText(), BifrostLanguageModel));
    end;

    /// <summary>
    /// Delegates to the current provider's ContinueWithToolResults.
    /// </summary>
    [NonDebuggable]
    procedure ContinueWithToolResults(ConversationState: Text; ToolResultsJson: Text): Text
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        Usage: Codeunit "LLM Usage Recorder ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit(ChatNotEnabledResponse());
        Provider := BifrostLanguageModel."Chat Provider";
        BuildArgument(BifrostLanguageModel, TempArgument);
        TempArgument.SetConversationState(ConversationState);
        TempArgument.SetToolResults(ToolResultsJson);
        Usage.BeginScope();
        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::ContinueWithToolResults);
        Usage.EndScope();
        LangModelSecrets.MarkApiKeyUsed(BifrostLanguageModel.Code);
        exit(ProviderBase.ApplyAccountFailureText(TempArgument.GetResultText(), BifrostLanguageModel));
    end;

    /// <summary>
    /// Delegates to the current provider's GetAvailableModels.
    /// </summary>
    /// <param name="TempNameValueBuffer">Temporary buffer to receive the model list.</param>
    /// <returns>True when at least one model was returned.</returns>
    procedure GetAvailableModels(var TempNameValueBuffer: Record "Name/Value Buffer" temporary): Boolean
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            Provider := Enum::"Bifrost LangModel Prov. ori"::None
        else
            Provider := BifrostLanguageModel."Chat Provider";
        BuildArgument(BifrostLanguageModel, TempArgument);
        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::GetAvailableModels);
        TempArgument.GetModels(TempNameValueBuffer);
        exit(TempArgument."Result Boolean");
    end;

    /// <summary>
    /// Removes the current user's personal API key for the active language model.
    /// </summary>
    procedure ClearCredentials()
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        LangModelSecrets: Codeunit "LangModel Secrets ori";
    begin
        if not ResolveChatLanguageModel(BifrostLanguageModel) then
            exit;
        LangModelSecrets.ClearUserKey(BifrostLanguageModel.Code);
    end;

    /// <summary>
    /// Resolves the language model for interactive Bifrost Chat.
    /// Try It wins, then the shared chain: user code, assigned group code, default group code, when that record exists. No Default fallback.
    /// </summary>
    local procedure ResolveChatLanguageModel(var LanguageModel: Record "Bifrost Language Model ori"): Boolean
    var
        Resolved: Record "Bifrost Language Model ori";
        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
        ResolvedCode: Code[20];
    begin
        if TestCtx.TryGetLanguageModel(Resolved) then begin
            LanguageModel := Resolved;
            exit(true);
        end;

        ResolvedCode := Resolver.ResolveForCurrentUser(Source);
        if ResolvedCode <> '' then
            if Resolved.Get(ResolvedCode) then begin
                LanguageModel := Resolved;
                exit(true);
            end;

        Clear(LanguageModel);
        exit(false);
    end;

    local procedure ChatNotEnabledResponse(): Text
    var
        ErrorJson: JsonObject;
        ResponseText: Text;
        ChatNotEnabledErr: Label 'Bifrost Chat is not enabled for this user. Set a Language Model Code on your Bifrost User Setup or on your Bifrost Group.', Comment = 'is-IS=Bifröst spjall er ekki virkt fyrir þennan notanda. Stilltu kóða mállíkans í Uppsetningu notanda Bifröst eða á Bifröst hópnum þínum.';
    begin
        ErrorJson.Add('error', ChatNotEnabledErr);
        ErrorJson.WriteTo(ResponseText);
        exit(ResponseText);
    end;

    [NonDebuggable]
    local procedure BuildArgument(var BifrostLanguageModel: Record "Bifrost Language Model ori"; var TempArgument: Record "Bifrost Chat Argument ori" temporary)
    var
        BifrostUserSetup: Record "User Setup ori";
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        ApiKeyValue: SecretText;
    begin
        TempArgument.Init();
        TempArgument."Language Model SystemId" := BifrostLanguageModel.SystemId;
        TempArgument."Base URL" := BifrostLanguageModel."Base URL";
        TempArgument.Model := BifrostLanguageModel.Model;
        TempArgument."Timeout Ms" := BifrostLanguageModel."Timeout Seconds" * 1000;
        TempArgument."Max Tokens" := BifrostLanguageModel."Max Tokens";
        TempArgument."Context Tokens" := BifrostLanguageModel.GetContextTokens();
        TempArgument."Chat Path" := BifrostLanguageModel."Chat Path";
        TempArgument."Models Path" := BifrostLanguageModel."Models Path";
        TempArgument.SetSkill(BifrostLanguageModel.GetSkill());

        BifrostUserSetup.SetLoadFields("User Security ID");
        if BifrostUserSetup.Get(UserSecurityId()) then
            TempArgument.SetUserPrompt(BifrostUserSetup.GetSystemPrompt());

        TempArgument."Debug Mode" := GetRequestDebugMode();

        if LangModelSecrets.TryGetApiKey(BifrostLanguageModel.Code, ApiKeyValue) then
            TempArgument.SetApiKey(ApiKeyValue);
    end;

    local procedure ExecuteProvider(var Provider: Interface "Bifrost LangModel Provider ori"; var TempArgument: Record "Bifrost Chat Argument ori" temporary; ProcType: Enum "Bifrost Chat Proc. Type ori")
    begin
        TempArgument."Procedure Type" := ProcType;
        TempArgument."Result Boolean" := false;
        TempArgument."Result Integer" := 0;
        TempArgument.SetResultText('');
        TempArgument.SetErrorMessage('');
        Provider.Execute(TempArgument);
    end;

    local procedure GetProviderBool(var Provider: Interface "Bifrost LangModel Provider ori"; var TempArgument: Record "Bifrost Chat Argument ori" temporary; ProcType: Enum "Bifrost Chat Proc. Type ori"): Boolean
    begin
        ExecuteProvider(Provider, TempArgument, ProcType);
        exit(TempArgument."Result Boolean");
    end;

    local procedure GetProviderText(var Provider: Interface "Bifrost LangModel Provider ori"; var TempArgument: Record "Bifrost Chat Argument ori" temporary; ProcType: Enum "Bifrost Chat Proc. Type ori"): Text
    begin
        ExecuteProvider(Provider, TempArgument, ProcType);
        exit(TempArgument.GetResultText());
    end;

    local procedure SetJsonProperty(var JObject: JsonObject; PropertyName: Text; Value: Boolean)
    begin
        if JObject.Contains(PropertyName) then
            JObject.Replace(PropertyName, Value)
        else
            JObject.Add(PropertyName, Value);
    end;

    local procedure SetJsonProperty(var JObject: JsonObject; PropertyName: Text; Value: Text)
    var
        JValue: JsonValue;
    begin
        JValue.SetValue(Value);
        if JObject.Contains(PropertyName) then
            JObject.Replace(PropertyName, JValue)
        else
            JObject.Add(PropertyName, JValue);
    end;

    // Provider-independent UI strings for the chat control add-in. Overrides any labels the provider supplied so translation is centralized.
    local procedure AddChatLabels(var ConfigObject: JsonObject)
    var
        Labels: JsonObject;
        ThinkingLbl: Label 'Thinking...', Comment = 'is-IS=Hugsar...';
        WaitingLbl: Label 'Waiting for response...', Comment = 'is-IS=Bíð eftir svari...';
        InputPlaceholderLbl: Label 'Ask about your Business Central data...', Comment = 'is-IS=Spurðu um Business Central-gögnin þín...';
        SendBtnLbl: Label 'Send', Comment = 'is-IS=Senda';
        ReadyToChatLbl: Label 'Ready to chat.', Comment = 'is-IS=Tilbúið að spjalla.';
        ConnectedLbl: Label 'Connected', Comment = 'is-IS=Tengt';
        ValidatingLbl: Label 'Validating connection...', Comment = 'is-IS=Staðfesti tengingu...';
        ToolErrorsLbl: Label 'Tool errors', Comment = 'is-IS=Verkfæravillur';
        FailedParseLbl: Label 'Failed to parse response.', Comment = 'is-IS=Ekki tókst að þátta svar.';
        InvalidFormatLbl: Label 'Invalid response format.', Comment = 'is-IS=Ógilt svarsnið.';
        FailedHistoryLbl: Label 'Failed to restore chat history.', Comment = 'is-IS=Ekki tókst að endurheimta spjallsögu.';
        SavePersonalKeyLbl: Label 'Save Personal Key', Comment = 'is-IS=Vista persónulegan lykil';
        SaveServiceKeyLbl: Label 'Save as Shared Key', Comment = 'is-IS=Vista sem sameiginlegan lykil';
        PersonalKeySavedLbl: Label 'Personal key saved. You can now chat.', Comment = 'is-IS=Persónulegur lykill vistaður. Nú getur þú spjallað.';
        ServiceKeySavedLbl: Label 'Shared key saved for all users in this company.', Comment = 'is-IS=Sameiginlegur lykill vistaður fyrir alla notendur í þessu fyrirtæki.';
        ServiceKeyExistsLbl: Label 'A shared key is configured. Enter a personal key to override it, or leave empty to use the shared key.', Comment = 'is-IS=Sameiginlegur lykill er stilltur. Sláðu inn persónulegan lykil til að hnekkja honum, eða skildu eftir autt til að nota sameiginlega lykilinn.';
        ChatDisabledLbl: Label 'Chat via Bifrost is disabled. Assign a Language Model with a provider in your Bifrost User Setup or on your Bifrost Group to enable chat.', Comment = 'is-IS=Spjall með Bifröst er óvirkt. Úthlutaðu mállíkani með veitanda í Uppsetningu notanda Bifröst eða á Bifröst hópnum þínum til að virkja spjall.';
        ApiKeyLabelLbl: Label 'API Key', Comment = 'is-IS=API-lykill';
        ApiKeyInstructionLbl: Label 'Enter your key to enable chat.', Comment = 'is-IS=Sláðu inn lykilinn þinn til að virkja spjall.';
    begin
        Labels.Add('thinking', ThinkingLbl);
        Labels.Add('waitingForResponse', WaitingLbl);
        Labels.Add('inputPlaceholder', InputPlaceholderLbl);
        Labels.Add('sendBtn', SendBtnLbl);
        Labels.Add('readyToChat', ReadyToChatLbl);
        Labels.Add('connected', ConnectedLbl);
        Labels.Add('validatingConnection', ValidatingLbl);
        Labels.Add('toolErrors', ToolErrorsLbl);
        Labels.Add('failedToParseResponse', FailedParseLbl);
        Labels.Add('invalidResponseFormat', InvalidFormatLbl);
        Labels.Add('failedRestoreHistory', FailedHistoryLbl);
        Labels.Add('savePersonalKey', SavePersonalKeyLbl);
        Labels.Add('saveServiceKey', SaveServiceKeyLbl);
        Labels.Add('apiKeySaved', PersonalKeySavedLbl);
        Labels.Add('serviceKeySaved', ServiceKeySavedLbl);
        Labels.Add('serviceKeyExists', ServiceKeyExistsLbl);
        Labels.Add('chatDisabled', ChatDisabledLbl);
        Labels.Add('apiKeyLabel', ApiKeyLabelLbl);
        Labels.Add('apiKeyInstruction', ApiKeyInstructionLbl);

        if ConfigObject.Contains('labels') then
            ConfigObject.Replace('labels', Labels)
        else
            ConfigObject.Add('labels', Labels);
    end;
}
