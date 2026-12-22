namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>
/// Writes one Request Log row per provider round, success or failure (#197). The metadata row (operation, method,
/// URL, status, duration, provider error type and reason) is always written; request and response bodies only in
/// request debug mode. Provider error text only, never prompt or response content or a key.
/// </summary>
codeunit 10035451 "LLM Call Log ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    /// <summary>Writes the provider-call row and returns its Request Log entry number.</summary>
    procedure WriteCall(Operation: Text[100]; RequestUrl: Text; HttpStatus: Integer; Elapsed: Duration; ErrorType: Text; ErrorReason: Text; RequestText: Text; ResponseText: Text): BigInteger
    var
        Setup: Record "Setup ori";
        Logger: Codeunit "Request Logger ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Success: Boolean;
        ErrorText: Text;
    begin
        Success := (HttpStatus >= 200) and (HttpStatus < 300);
        if not Success then
            ErrorText := ErrorDetail(HttpStatus, ErrorType, ErrorReason);
        // #215: no provider text for an account failure, not even in debug mode.
        if ProviderBase.IsAccountClass(ErrorReason) then
            ResponseText := '';
        if not Setup.GetRequestDebugMode() then begin
            RequestText := '';
            ResponseText := '';
        end;
        Logger.InsertLog(Operation, 'POST', RequestUrl, 'LLM', HttpStatus, Elapsed, Success, ErrorText, RequestText, ResponseText, Enum::"Request Log Type ori"::LLM);
        exit(Logger.GetLastEntryNo());
    end;

    /// <summary>Returns "HTTP_400 invalid_request_error: message" (type and message only when the provider sent them).</summary>
    procedure ErrorDetail(HttpStatus: Integer; ErrorType: Text; ErrorReason: Text) Detail: Text
    begin
        if HttpStatus = 0 then
            Detail := 'TRANSPORT_OR_INVALID_RESPONSE'
        else
            Detail := 'HTTP_' + Format(HttpStatus, 0, 9);
        if ErrorType <> '' then
            Detail += ' ' + ErrorType;
        if ErrorReason <> '' then
            Detail += ': ' + ErrorReason;
    end;
}
