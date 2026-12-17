namespace Origo.Bifrost.LanguageModels.Test;
using Microsoft.Utilities;
using Origo.Bifrost.LanguageModels;
using Origo.Bifrost;
using System.AI;

using System.TestLibraries.Utilities;

/// <summary>
/// Configurable mock implementation of the "Bifrost LangModel Provider ori" interface for unit testing
/// the dispatcher in "Bifrost Chat Mgt ori". SingleInstance so tests can pre-configure return values
/// and inspect which methods were called and with which arguments.
/// </summary>
codeunit 96001 "Mock Bifrost Chat Provider" implements "Bifrost LangModel Provider ori"
{
    Access = Internal;
    SingleInstance = true;

    var
        LastSendPayload: Text;
        LastCompletePayload: Text;
        LastConversationState: Text;
        LastToolResultsJson: Text;
        LastBaseUrl: Text;
        LastModel: Text;
        LastChatPath: Text;
        LastModelsPath: Text;
        LastApiKey: Text;
        LastTimeoutMs: Integer;
        LastMaxTokens: Integer;
        LastDebugMode: Boolean;
        SendResponseValue: Text;
        ContinueResponseValue: Text;
        CompleteResponseValue: Text;
        CompletePromptCalled: Boolean;
        ConfigJsonValue: Text;
        IsConfiguredValue: Boolean;
        IsConfiguredCalled: Boolean;
        BuildConfigCalled: Boolean;
        SendChatMessageCalled: Boolean;
        ContinueWithToolResultsCalled: Boolean;
        GetAvailableModelsCalled: Boolean;
        ModelCount: Integer;
        RejectCopilotWrite: Boolean;
        ScriptedAnswers: List of [Text];
        SendPayloads: List of [Text];
        ToolResultsLog: List of [Text];
        StatesLog: List of [Text];
        RoundCount: Integer;
        NoSplitTools: Boolean;
        StampProbeAppId: Guid;
        StampProbeCode: Code[50];
        StampProbeActive: Boolean;
        StampLog: List of [DateTime];

    /// <summary>
    /// Records the requested mock operation and returns configured fixture results through the temporary argument.
    /// </summary>
    procedure Execute(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        ProcType: Enum "Bifrost Chat Proc. Type ori";
    begin
        ProcType := Argument."Procedure Type";
        case ProcType of
            ProcType::IsConfigured:
                begin
                    IsConfiguredCalled := true;
                    Argument."Result Boolean" := IsConfiguredValue;
                end;
            ProcType::BuildConfigJson:
                begin
                    BuildConfigCalled := true;
                    Argument.SetResultText(ConfigJsonValue);
                end;
            ProcType::SendChatMessage:
                begin
                    SendChatMessageCalled := true;
                    LastSendPayload := Argument.GetPayload();
                    SendPayloads.Add(LastSendPayload);
                    RoundCount += 1;
                    RecordStamp();
                    CaptureArgument(Argument);
                    Argument.SetResultText(NextAnswer(SendResponseValue));
                end;
            ProcType::CompletePrompt:
                begin
                    CompletePromptCalled := true;
                    LastCompletePayload := Argument.GetPayload();
                    CaptureArgument(Argument);
                    Argument.SetResultText(CompleteResponseValue);
                end;
            ProcType::ContinueWithToolResults:
                begin
                    ContinueWithToolResultsCalled := true;
                    LastConversationState := Argument.GetConversationState();
                    LastToolResultsJson := Argument.GetToolResults();
                    ToolResultsLog.Add(LastToolResultsJson);
                    StatesLog.Add(LastConversationState);
                    RoundCount += 1;
                    RecordStamp();
                    Argument.SetResultText(NextAnswer(ContinueResponseValue));
                end;
            ProcType::GetAvailableModels:
                begin
                    GetAvailableModelsCalled := true;
                    PopulateModels(Argument);
                end;
            ProcType::TestConnection:
                Argument."Result Boolean" := true;
            ProcType::GetTokenUsage:
                begin
                    Argument."Input Tokens" := 0;
                    Argument."Output Tokens" := 0;
                end;
            ProcType::GetProviderName:
                Argument.SetResultText('Mock');
            ProcType::RequiresApiKey:
                Argument."Result Boolean" := true;
            ProcType::HasServiceKeyPermission:
                Argument."Result Boolean" := false;
            ProcType::SupportsSplitToolExecution:
                Argument."Result Boolean" := not NoSplitTools;
            ProcType::SupportsModelSelection:
                Argument."Result Boolean" := true;
            ProcType::SupportsToolCalling:
                Argument."Result Boolean" := true;
            ProcType::HasExternalEndpoint:
                Argument."Result Boolean" := true;
            ProcType::GetApiKeyLabel:
                Argument.SetResultText('API Key');
            ProcType::GetApiKeyInstruction:
                Argument.SetResultText('Enter your mock provider API key.');
            ProcType::GetApiKeyPlaceholder:
                Argument.SetResultText('sk-mock-...');
            ProcType::GetApiKeyDocsUrl:
                Argument.SetResultText('https://mock.test/keys');
            ProcType::GetApiKeyDocsLinkText:
                Argument.SetResultText('Get a mock key');
            ProcType::GetServiceKeyDescription:
                Argument.SetResultText('Shared by all users in this company without a personal key.');
            ProcType::GetDefaultBaseUrl:
                Argument.SetResultText('https://api.mock.test');
            ProcType::GetDefaultModel:
                Argument.SetResultText('mock-model-v1');
            ProcType::GetDefaultSkillUrl,
            ProcType::GetDefaultSkillText:
                Argument.SetResultText('');
            ProcType::GetMaxToolCount:
                Argument."Result Integer" := 0;
            ProcType::GetDefaultTimeoutSeconds:
                Argument."Result Integer" := 120;
            ProcType::GetDefaultMaxTokens:
                Argument."Result Integer" := 4096;
            ProcType::GetDefaultContextTokens:
                Argument."Result Integer" := 32000;
        end;
    end;

    local procedure PopulateModels(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        i: Integer;
    begin
        for i := 1 to ModelCount do begin
            TempNameValueBuffer.Init();
            TempNameValueBuffer.ID := i;
            TempNameValueBuffer.Name := CopyStr('model-' + Format(i), 1, MaxStrLen(TempNameValueBuffer.Name));
            TempNameValueBuffer.Value := CopyStr('Model ' + Format(i), 1, MaxStrLen(TempNameValueBuffer.Value));
            TempNameValueBuffer.Insert();
        end;
        Argument.SetModels(TempNameValueBuffer);
        Argument."Result Boolean" := ModelCount > 0;
    end;

    local procedure NextAnswer(DefaultAnswer: Text) Answer: Text
    begin
        if ScriptedAnswers.Count() = 0 then
            exit(DefaultAnswer);
        Answer := ScriptedAnswers.Get(1);
        ScriptedAnswers.RemoveAt(1);
    end;

    /// <summary>
    /// Queues one scripted answer (a tool_calls or reply JSON) for the next SendChatMessage or ContinueWithToolResults.
    /// </summary>
    procedure EnqueueAnswer(AnswerJson: Text)
    begin
        ScriptedAnswers.Add(AnswerJson);
    end;

    /// <summary>
    /// Makes the mock answer SupportsSplitToolExecution with false.
    /// </summary>
    procedure SetNoSplitToolExecution(Value: Boolean)
    begin
        NoSplitTools := Value;
    end;

    /// <summary>
    /// Returns the payloads of every SendChatMessage call of the run.
    /// </summary>
    procedure GetSendPayloads(): List of [Text]
    begin
        exit(SendPayloads);
    end;

    /// <summary>
    /// Returns the tool results text of every ContinueWithToolResults call of the run.
    /// </summary>
    procedure GetToolResultsLog(): List of [Text]
    begin
        exit(ToolResultsLog);
    end;

    /// <summary>
    /// Returns the conversation state of every ContinueWithToolResults call of the run.
    /// </summary>
    procedure GetStatesLog(): List of [Text]
    begin
        exit(StatesLog);
    end;

    /// <summary>
    /// Returns the number of provider requests (SendChatMessage plus ContinueWithToolResults) since Reset.
    /// </summary>
    procedure GetRoundCount(): Integer
    begin
        exit(RoundCount);
    end;

    /// <summary>
    /// Makes the mock read the "Last Used On" stamp of one App Secret at every provider request (AC14 of #101).
    /// </summary>
    /// <param name="AppId">The app id of the secret.</param>
    /// <param name="SecretCode">The secret code to watch.</param>
    procedure SetStampProbe(AppId: Guid; SecretCode: Code[50])
    begin
        StampProbeAppId := AppId;
        StampProbeCode := SecretCode;
        StampProbeActive := true;
    end;

    /// <summary>
    /// Returns the "Last Used On" values the stamp probe read, one per provider request.
    /// </summary>
    /// <returns>List of DateTime. 0DT when the key had no stamp at that request.</returns>
    procedure GetStampLog(): List of [DateTime]
    begin
        exit(StampLog);
    end;

    local procedure RecordStamp()
    var
        AppSecret: Record "App Secret ori";
    begin
        if not StampProbeActive then
            exit;
        AppSecret.SetLoadFields("Last Used On");
        if AppSecret.Get(StampProbeAppId, StampProbeCode) then
            StampLog.Add(AppSecret."Last Used On")
        else
            StampLog.Add(0DT);
    end;

    /// <summary>Resets all mock state — call from each test's Initialize.</summary>
    procedure Reset()
    begin
        NoSplitTools := false;
        StampProbeActive := false;
        Clear(StampProbeAppId);
        StampProbeCode := '';
        Clear(StampLog);
        Clear(ScriptedAnswers);
        Clear(SendPayloads);
        Clear(ToolResultsLog);
        Clear(StatesLog);
        RoundCount := 0;
        RejectCopilotWrite := false;
        LastSendPayload := '';
        LastCompletePayload := '';
        LastConversationState := '';
        LastToolResultsJson := '';
        LastBaseUrl := '';
        LastModel := '';
        LastChatPath := '';
        LastModelsPath := '';
        LastApiKey := '';
        LastTimeoutMs := 0;
        LastMaxTokens := 0;
        LastDebugMode := false;
        SendResponseValue := '';
        ContinueResponseValue := '';
        CompleteResponseValue := '';
        CompletePromptCalled := false;
        ConfigJsonValue := '';
        IsConfiguredValue := false;
        IsConfiguredCalled := false;
        BuildConfigCalled := false;
        SendChatMessageCalled := false;
        ContinueWithToolResultsCalled := false;
        GetAvailableModelsCalled := false;
        ModelCount := 0;
    end;

    /// <summary>
    /// Sets the mock is configured fixture.
    /// </summary>
    procedure SetIsConfigured(Value: Boolean)
    begin
        IsConfiguredValue := Value;
    end;

    /// <summary>
    /// Sets the mock config JSON fixture.
    /// </summary>
    procedure SetConfigJson(Json: Text)
    begin
        ConfigJsonValue := Json;
    end;

    /// <summary>
    /// Sets the mock send response fixture.
    /// </summary>
    procedure SetSendResponse(ResponseJson: Text)
    begin
        SendResponseValue := ResponseJson;
    end;

    /// <summary>
    /// Sets the mock CompletePrompt response fixture used by LLM.Prompt.Complete tests.
    /// </summary>
    procedure SetCompleteResponse(ResponseJson: Text)
    begin
        CompleteResponseValue := ResponseJson;
    end;

    /// <summary>
    /// Returns whether the mock received a CompletePrompt call.
    /// </summary>
    procedure WasCompletePromptCalled(): Boolean
    begin
        exit(CompletePromptCalled);
    end;

    /// <summary>
    /// Sets the mock continue response fixture.
    /// </summary>
    procedure SetContinueResponse(ResponseJson: Text)
    begin
        ContinueResponseValue := ResponseJson;
    end;

    /// <summary>
    /// Sets the mock model count fixture.
    /// </summary>
    procedure SetModelCount(Count: Integer)
    begin
        ModelCount := Count;
    end;

    /// <summary>
    /// Returns the send payload captured by the last mock operation.
    /// </summary>
    procedure GetLastSendPayload(): Text
    begin
        exit(LastSendPayload);
    end;

    /// <summary>Returns the payload the last CompletePrompt call received, with the systemPrompt the provider would send.</summary>
    procedure GetLastCompletePayload(): Text
    begin
        exit(LastCompletePayload);
    end;

    [NonDebuggable]
    local procedure CaptureArgument(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        LastBaseUrl := Argument."Base URL";
        LastModel := Argument.Model;
        LastChatPath := Argument."Chat Path";
        LastModelsPath := Argument."Models Path";
        LastApiKey := Argument.GetApiKeyIndicator();
        LastTimeoutMs := Argument."Timeout Ms";
        LastMaxTokens := Argument."Max Tokens";
        LastDebugMode := Argument."Debug Mode";
    end;

    /// <summary>
    /// Returns the base URL captured by the last mock operation.
    /// </summary>
    procedure GetLastBaseUrl(): Text
    begin
        exit(LastBaseUrl);
    end;

    /// <summary>
    /// Returns the model captured by the last mock operation.
    /// </summary>
    procedure GetLastModel(): Text
    begin
        exit(LastModel);
    end;

    /// <summary>
    /// Returns the chat path captured by the last mock operation.
    /// </summary>
    procedure GetLastChatPath(): Text
    begin
        exit(LastChatPath);
    end;

    /// <summary>
    /// Returns the models path captured by the last mock operation.
    /// </summary>
    procedure GetLastModelsPath(): Text
    begin
        exit(LastModelsPath);
    end;

    /// <summary>
    /// Returns the API key captured by the last mock operation.
    /// </summary>
    [NonDebuggable]
    procedure GetLastApiKey(): Text
    begin
        exit(LastApiKey);
    end;

    /// <summary>
    /// Returns the timeout in milliseconds captured by the last mock operation.
    /// </summary>
    procedure GetLastTimeoutMs(): Integer
    begin
        exit(LastTimeoutMs);
    end;

    /// <summary>
    /// Returns the max tokens captured by the last mock operation.
    /// </summary>
    procedure GetLastMaxTokens(): Integer
    begin
        exit(LastMaxTokens);
    end;

    /// <summary>
    /// Returns the debug mode captured by the last mock operation.
    /// </summary>
    procedure GetLastDebugMode(): Boolean
    begin
        exit(LastDebugMode);
    end;

    /// <summary>
    /// Reports whether the mock is configured operation was called.
    /// </summary>
    procedure WasIsConfiguredCalled(): Boolean
    begin
        exit(IsConfiguredCalled);
    end;

    /// <summary>
    /// Reports whether the mock build config operation was called.
    /// </summary>
    procedure WasBuildConfigCalled(): Boolean
    begin
        exit(BuildConfigCalled);
    end;

    /// <summary>
    /// Reports whether the mock send chat message operation was called.
    /// </summary>
    procedure WasSendChatMessageCalled(): Boolean
    begin
        exit(SendChatMessageCalled);
    end;

    /// <summary>
    /// Reports whether the mock continue with tool results operation was called.
    /// </summary>
    procedure WasContinueWithToolResultsCalled(): Boolean
    begin
        exit(ContinueWithToolResultsCalled);
    end;

    /// <summary>
    /// Returns the conversation state captured by the last mock operation.
    /// </summary>
    procedure GetLastConversationState(): Text
    begin
        exit(LastConversationState);
    end;

    /// <summary>
    /// Returns the tool results JSON captured by the last mock operation.
    /// </summary>
    procedure GetLastToolResultsJson(): Text
    begin
        exit(LastToolResultsJson);
    end;

    /// <summary>
    /// Reports whether the mock get available models operation was called.
    /// </summary>
    procedure WasGetAvailableModelsCalled(): Boolean
    begin
        exit(GetAvailableModelsCalled);
    end;
    /// <summary>
    /// Arms a test-only failure at the real COPILOT model write without bypassing capability registration.
    /// </summary>
    procedure SetRejectCopilotWrite(Value: Boolean)
    begin
        RejectCopilotWrite := Value;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Bifrost Language Model ori", 'OnBeforeInsertEvent', '', false, false)]
    local procedure RejectCopilotInsert(var Rec: Record "Bifrost Language Model ori"; RunTrigger: Boolean)
    begin
        CheckCopilotWrite(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Bifrost Language Model ori", 'OnBeforeModifyEvent', '', false, false)]
    local procedure RejectCopilotModify(var Rec: Record "Bifrost Language Model ori"; var xRec: Record "Bifrost Language Model ori"; RunTrigger: Boolean)
    begin
        CheckCopilotWrite(Rec);
    end;

    local procedure CheckCopilotWrite(var LanguageModel: Record "Bifrost Language Model ori")
    var
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        CopilotCapability: Codeunit "Copilot Capability";
        Assert: Codeunit "Library Assert";
        RejectedWriteErr: Label 'PR57 test rejected COPILOT model write.', Locked = true;
    begin
        if LanguageModel.IsTemporary() or not RejectCopilotWrite or (LanguageModel.Code <> 'COPILOT') then
            exit;
        Assert.IsTrue(CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Bifrost Chat ori", LangModelSecrets.GetAppId()), 'Capability registration must precede model initialization.');
        Error(RejectedWriteErr);
    end;

}
