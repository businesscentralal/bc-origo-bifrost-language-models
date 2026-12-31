namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>Records one content-free usage row and telemetry event for each provider request.</summary>
codeunit 10035440 "LLM Usage Recorder ori"
{
    Access = Internal;
    SingleInstance = true;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        TempContext: Record "LLM Usage Log ori" temporary;
        TempPending: Record "LLM Usage Log ori" temporary;
        PendingStatuses: Dictionary of [BigInteger, Integer];
        UsageRecordLbl: Label 'Usage record for provider call (entry %1)', Comment = '%1 = Request Log entry number of the provider call, is-IS=Notkunarskrá fyrir kall til veitanda (færsla %1)';
        UsageRecordNoCallLbl: Label 'Usage record for provider call', Comment = 'is-IS=Notkunarskrá fyrir kall til veitanda';
        ScopeDepth: Integer;
        SequenceNo: BigInteger;
        PendingCalls: JsonArray;
        CallCounter: Integer;
        CallEntryNos: Dictionary of [Integer, BigInteger];

    /// <summary>Resolves call metadata without retaining the prompt, response or credentials.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Bifrost Language Model ori", 'R', InherentPermissionsScope::Both)]
    procedure SetContext(var Argument: Record "Bifrost Chat Argument ori" temporary)
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        Clear(TempContext);
        LanguageModel.SetLoadFields(Code, "Chat Provider", Model, "Input Price per 1M", "Output Price per 1M", "Usage Currency Code");
        if LanguageModel.GetBySystemId(Argument."Language Model SystemId") then begin
            TempContext."Language Model Code" := LanguageModel.Code;
            TempContext.Provider := LanguageModel."Chat Provider";
            TempContext."Model ID" := LanguageModel.Model;
            TempContext."Input Price per 1M" := LanguageModel."Input Price per 1M";
            TempContext."Output Price per 1M" := LanguageModel."Output Price per 1M";
            TempContext."Currency Code" := LanguageModel."Usage Currency Code";
        end else
            TempContext."Model ID" := Argument.Model;
        TempContext."Invocation Source" := Argument."Invocation Source";
        if TempContext."Invocation Source" = '' then
            if Argument."Procedure Type" = Argument."Procedure Type"::CompletePrompt then
                TempContext."Invocation Source" := 'LLM.Prompt.Complete'
            else
                TempContext."Invocation Source" := 'Chat';
    end;

    /// <summary>Snapshots metadata and price immediately before the provider call.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Bifrost Language Model ori", 'R', InherentPermissionsScope::Both)]
    procedure BeginCall(var TempEntry: Record "LLM Usage Log ori" temporary)
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        TempEntry := TempContext;
        TempEntry."Entry No." := 0;
        TempEntry."Called At" := CurrentDateTime();
        Evaluate(TempEntry."Call Date", CopyStr(Format(TempEntry."Called At", 0, 9), 1, 10), 9);
        TempEntry.Company := CopyStr(CompanyName(), 1, MaxStrLen(TempEntry.Company));
        TempEntry."User Security ID" := UserSecurityId();
        LanguageModel.SetLoadFields("Input Price per 1M", "Output Price per 1M", "Usage Currency Code");
        if LanguageModel.Get(TempEntry."Language Model Code") then begin
            TempEntry."Input Price per 1M" := LanguageModel."Input Price per 1M";
            TempEntry."Output Price per 1M" := LanguageModel."Output Price per 1M";
            TempEntry."Currency Code" := LanguageModel."Usage Currency Code";
        end;
    end;

    /// <summary>Persists only numeric usage and controlled failure codes; response content is never stored.</summary>
    procedure FinishCall(var TempEntry: Record "LLM Usage Log ori" temporary; Response: JsonObject; Success: Boolean; HttpStatus: Integer)
    begin
        FinishCall(TempEntry, Response, Success, HttpStatus, 0, '', '');
    end;

    /// <summary>As above; also keeps the provider-call Request Log entry and, for a failure, the provider error type and reason (#197).</summary>
    procedure FinishCall(var TempEntry: Record "LLM Usage Log ori" temporary; Response: JsonObject; Success: Boolean; HttpStatus: Integer; CallNo: Integer; ErrorType: Text; ErrorReason: Text)
    var
        UsageSetup: Record "LLM Usage Setup ori";
        CallLog: Codeunit "LLM Call Log ori";
    begin
        // #197: usage recording is off by default; nothing is buffered, logged or sent to telemetry then.
        if not UsageSetup.IsRecordingEnabled() then
            exit;
        TempEntry."Duration Ms" := CurrentDateTime() - TempEntry."Called At";
        TempEntry.Success := Success;
        TempEntry."Usage Not Reported" := true;
        TempEntry."Call Request Log Entry No." := CallNo;
        if Success then
            ReadUsage(Response, TempEntry)
        else
            if HttpStatus = 0 then
                TempEntry."Error Code" := 'TRANSPORT_OR_INVALID_RESPONSE'
            else
                TempEntry."Error Code" := CopyStr(CallLog.ErrorDetail(HttpStatus, ErrorType, ''), 1, MaxStrLen(TempEntry."Error Code"));
        if not Success then
            TempEntry."Error Reason" := CopyStr(CallLog.ErrorDetail(HttpStatus, ErrorType, ErrorReason), 1, MaxStrLen(TempEntry."Error Reason"));
        TempEntry.Cost := (TempEntry."Input Tokens" * TempEntry."Input Price per 1M" + TempEntry."Output Tokens" * TempEntry."Output Price per 1M") / 1000000;
        SequenceNo += 1;
        TempPending := TempEntry;
        TempPending."Entry No." := SequenceNo;
        TempPending.Insert();
        PendingStatuses.Add(SequenceNo, HttpStatus);
    end;

    /// <summary>
    /// Queues the Request Log row of one provider round (#197 AC04) and returns its call number. The row is written when the
    /// outermost scope ends, because provider rounds run inside try functions that cannot insert. Always queued, whether or
    /// not usage recording is on. Outside a scope the row is written at once.
    /// </summary>
    procedure QueueCall(Operation: Text; RequestUrl: Text; HttpStatus: Integer; Elapsed: Duration; ErrorType: Text; ErrorReason: Text; RequestText: Text; ResponseText: Text): Integer
    var
        CallLog: Codeunit "LLM Call Log ori";
        Call: JsonObject;
    begin
        CallCounter += 1;
        if ScopeDepth = 0 then begin
            CallEntryNos.Set(CallCounter, CallLog.WriteCall(CopyStr(Operation, 1, 100), RequestUrl, HttpStatus, Elapsed, ErrorType, ErrorReason, RequestText, ResponseText));
            exit(CallCounter);
        end;
        Call.Add('no', CallCounter);
        Call.Add('operation', Operation);
        Call.Add('url', RequestUrl);
        Call.Add('status', HttpStatus);
        Call.Add('elapsed', Format(Elapsed, 0, 9));
        Call.Add('type', ErrorType);
        Call.Add('reason', ErrorReason);
        Call.Add('request', RequestText);
        Call.Add('response', ResponseText);
        PendingCalls.Add(Call);
        exit(CallCounter);
    end;

    local procedure WritePendingCalls()
    var
        CallLog: Codeunit "LLM Call Log ori";
        CallToken: JsonToken;
        Call: JsonObject;
        Elapsed: Duration;
    begin
        foreach CallToken in PendingCalls do begin
            Call := CallToken.AsObject();
            Evaluate(Elapsed, Call.GetText('elapsed'), 9);
            CallEntryNos.Set(Call.GetInteger('no'), CallLog.WriteCall(CopyStr(Call.GetText('operation'), 1, 100), Call.GetText('url'), Call.GetInteger('status'), Elapsed,
                Call.GetText('type'), Call.GetText('reason'), Call.GetText('request'), Call.GetText('response')));
        end;
        Clear(PendingCalls);
    end;

    /// <summary>Links the newest buffered usage row to the Request Log entry of the provider call it records (#197).</summary>
    procedure LinkLastCall(CallNo: Integer)
    begin
        if (ScopeDepth = 0) or (SequenceNo = 0) then
            exit;
        if TempPending.Get(SequenceNo) then
            if TempPending."Call Request Log Entry No." = 0 then begin
                TempPending."Call Request Log Entry No." := CallNo;
                TempPending.Modify();
            end;
    end;

    /// <summary>Defers database writes while provider rounds and Foundation tools are still running.</summary>
    procedure BeginScope()
    begin
        if ScopeDepth = 0 then begin
            TempPending.Reset();
            TempPending.DeleteAll();
            Clear(PendingStatuses);
            SequenceNo := 0;
            Clear(PendingCalls);
            Clear(CallEntryNos);
            CallCounter := 0;
        end;
        ScopeDepth += 1;
    end;

    /// <summary>Persists each buffered request once, after the outermost operation finishes.</summary>
    procedure EndScope()
    var
        TempEntry: Record "LLM Usage Log ori" temporary;
        TempSaved: Record "LLM Usage Log ori" temporary;
        BudgetMonitor: Codeunit "LLM Budget Monitor ori";
    begin
        if ScopeDepth = 0 then
            exit;
        ScopeDepth -= 1;
        if ScopeDepth > 0 then
            exit;
        WritePendingCalls();
        if TempPending.FindSet() then
            repeat
                TempEntry := TempPending;
                TempEntry."Entry No." := 0;
                if not CallEntryNos.Get(TempPending."Call Request Log Entry No.", TempEntry."Call Request Log Entry No.") then
                    TempEntry."Call Request Log Entry No." := 0;
                Persist(TempEntry, PendingStatuses.Get(TempPending."Entry No."));
                TempSaved := TempEntry;
                TempSaved.Insert();
            until TempPending.Next() = 0;
        TempPending.DeleteAll();
        Clear(PendingStatuses);
        // #218: last, in the same transaction and without a commit. A listener may call a language model itself.
        BudgetMonitor.ReportSaved(TempSaved);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"LLM Usage Log ori", 'I', InherentPermissionsScope::Both)]
    local procedure Persist(var TempEntry: Record "LLM Usage Log ori" temporary; HttpStatus: Integer)
    var
        UsageLog: Record "LLM Usage Log ori";
        RequestLogger: Codeunit "Request Logger ori";
        Dimensions: Dictionary of [Text, Text];
        Description: Text;
    begin
        // The correlated Request Log is metadata-only even when request debugging is enabled.
        // #197 AC05: a usage record, not a call: no HTTP method, a description and the entry of the provider call it records.
        if TempEntry."Call Request Log Entry No." <> 0 then
            Description := StrSubstNo(UsageRecordLbl, TempEntry."Call Request Log Entry No.")
        else
            Description := UsageRecordNoCallLbl;
        RequestLogger.InsertLog(CopyStr(Description, 1, 100), '', '', 'LLM', HttpStatus, TempEntry."Duration Ms", TempEntry.Success, TempEntry."Error Reason", '', '', Enum::"Request Log Type ori"::LLM);
        TempEntry."Request Log Entry No." := RequestLogger.GetLastEntryNo();
        UsageLog := TempEntry;
        UsageLog.Insert(true);
        TempEntry."Entry No." := UsageLog."Entry No.";
        Dimensions := GetTelemetryDimensions(TempEntry);
        Session.LogMessage('ORI-LM-USAGE', 'Language model call usage', Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
    end;

    /// <summary>Returns the complete allowlist of telemetry dimensions; no user or request content is included.</summary>
    procedure GetTelemetryDimensions(TempEntry: Record "LLM Usage Log ori" temporary) Dimensions: Dictionary of [Text, Text]
    begin
        Dimensions.Add('model', TempEntry."Model ID");
        Dimensions.Add('provider', Format(TempEntry.Provider.AsInteger(), 0, 9));
        Dimensions.Add('source', TempEntry."Invocation Source");
        Dimensions.Add('inputTokens', Format(TempEntry."Input Tokens", 0, 9));
        Dimensions.Add('outputTokens', Format(TempEntry."Output Tokens", 0, 9));
        Dimensions.Add('cachedTokens', Format(TempEntry."Cached Tokens", 0, 9));
        Dimensions.Add('reasoningTokens', Format(TempEntry."Reasoning Tokens", 0, 9));
        Dimensions.Add('success', Format(TempEntry.Success, 0, 9));
        Dimensions.Add('errorCode', TempEntry."Error Code");
        Dimensions.Add('usageNotReported', Format(TempEntry."Usage Not Reported", 0, 9));
    end;

    local procedure ReadUsage(Response: JsonObject; var TempEntry: Record "LLM Usage Log ori" temporary)
    var
        Token: JsonToken;
        Usage: JsonObject;
        Details: JsonObject;
    begin
        if Response.Get('usageMetadata', Token) and Token.IsObject() then begin
            Usage := Token.AsObject();
            TempEntry."Input Tokens" := Number(Usage, 'promptTokenCount');
            TempEntry."Output Tokens" := Number(Usage, 'candidatesTokenCount');
            TempEntry."Cached Tokens" := Number(Usage, 'cachedContentTokenCount');
            TempEntry."Reasoning Tokens" := Number(Usage, 'thoughtsTokenCount');
            TempEntry."Usage Not Reported" := false;
            exit;
        end;
        if not Response.Get('usage', Token) then
            exit;
        if not Token.IsObject() then
            exit;
        Usage := Token.AsObject();
        TempEntry."Usage Not Reported" := false;
        if Usage.Contains('input_tokens') then begin
            TempEntry."Input Tokens" := Number(Usage, 'input_tokens');
            TempEntry."Output Tokens" := Number(Usage, 'output_tokens');
            TempEntry."Cached Tokens" := Number(Usage, 'cache_read_input_tokens');
            TempEntry."Cache Creation Tokens" := Number(Usage, 'cache_creation_input_tokens');
        end else begin
            TempEntry."Input Tokens" := Number(Usage, 'prompt_tokens');
            TempEntry."Output Tokens" := Number(Usage, 'completion_tokens');
        end;
        if Usage.Get('prompt_tokens_details', Token) or Usage.Get('input_tokens_details', Token) then
            if Token.IsObject() then begin
                Details := Token.AsObject();
                TempEntry."Cached Tokens" := Number(Details, 'cached_tokens');
            end;
        if Usage.Get('completion_tokens_details', Token) or Usage.Get('output_tokens_details', Token) then
            if Token.IsObject() then begin
                Details := Token.AsObject();
                TempEntry."Reasoning Tokens" := Number(Details, 'reasoning_tokens');
            end;
    end;

    local procedure Number(Source: JsonObject; KeyName: Text): BigInteger
    var
        Value: BigInteger;
    begin
        if TryReadNumber(Source, KeyName, Value) then
            if Value > 0 then
                exit(Value);
        exit(0);
    end;

    [TryFunction]
    local procedure TryReadNumber(Source: JsonObject; KeyName: Text; var Value: BigInteger)
    var
        Token: JsonToken;
    begin
        Value := 0;
        if Source.Get(KeyName, Token) then
            if Token.IsValue() then
                if not Token.AsValue().IsNull() then
                    Value := Token.AsValue().AsBigInteger();
    end;
}
