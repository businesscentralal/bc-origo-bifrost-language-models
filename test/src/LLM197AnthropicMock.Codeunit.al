namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>Scripted Anthropic Messages answers for issue 197; captures every request body. No credentials, no network.</summary>
codeunit 96176 "LLM 197 Anthropic Mock"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Requests: List of [Text];

    /// <summary>Queues the next answer; answers are used in order, the last one repeats.</summary>
    procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    /// <summary>Number of requests the proxy sent.</summary>
    procedure GetCallCount(): Integer
    begin
        exit(Requests.Count());
    end;

    /// <summary>Request body of the n-th call (1-based).</summary>
    procedure GetRequest(CallNo: Integer): JsonObject
    var
        Request: JsonObject;
    begin
        Request.ReadFrom(Requests.Get(CallNo));
        exit(Request);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Anthropic LangModel Proxy ori", 'OnBeforeMessagesPostWithStatus', '', false, false)]
    local procedure Anthropic(BaseUrl: Text; RequestBody: JsonObject; var Handled: Boolean; var HttpStatus: Integer; var ResponseText: Text)
    var
        RequestText: Text;
        Index: Integer;
    begin
        RequestBody.WriteTo(RequestText);
        Requests.Add(RequestText);
        Index := Requests.Count();
        if Index > Statuses.Count() then
            Index := Statuses.Count();
        Handled := true;
        HttpStatus := Statuses.Get(Index);
        ResponseText := Bodies.Get(Index);
    end;
}
