namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>Story 189: dispatcher setup status, read-only metadata, localization and app-id isolation.</summary>
codeunit 96089 "LangModel 189 Status Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>No model is not ready even if the old wizard is complete.</summary>
    [Test]
    procedure MissingModelIsNotReady()
    var
        Result: JsonObject;
    begin
        Initialize();
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, false);
        AssertStep(Result, 0, 'MODEL', false);
        Assert.AreNotEqual('', TextOf(Result, 'nextStep'), 'A missing model has an action.');
    end;

    /// <summary>A provider without a stored or default endpoint is incomplete.</summary>
    [Test]
    procedure IncompleteEndpointIsNotReady()
    var
        Result: JsonObject;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Custom LLM", '', true);
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, false);
        AssertStep(Result, 0, 'MODEL', false);
        AssertStep(Result, 1, 'ACCESS', false);
    end;

    /// <summary>A configured endpoint without credentials is not ready and directs setup.</summary>
    [Test]
    procedure MissingKeyIsNotReady()
    var
        Result: JsonObject;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Custom LLM", 'https://example.invalid/x189/', true);
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, false);
        AssertStep(Result, 0, 'MODEL', true);
        AssertStep(Result, 1, 'ACCESS', false);
        Assert.IsTrue(Result.Contains('nextPageUrl'), 'Incomplete access opens setup.');
    end;

    /// <summary>A no-key mock provider is fully configured without any provider call.</summary>
    [Test]
    procedure ReadyModelHasReadActionAndDetail()
    var
        Result: JsonObject;
        Token: JsonToken;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Status Mock", '', true);
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, true);
        AssertStep(Result, 0, 'MODEL', true);
        AssertStep(Result, 1, 'ACCESS', true);
        AssertStep(Result, 2, 'HTTP', true);
        Assert.AreEqual('Help.MessageTypes.Get', TextOf(Result, 'nextMessageType'), 'Ready action must read metadata.');
        Assert.IsTrue(Result.Get('notes', Token), 'Detail contains notes.');
        Assert.AreEqual(3, Token.AsArray().Count(), 'Three scope notes: status order, chat, Copilot.');
        Assert.IsTrue(Result.Get('setupSteps', Token), 'Detail contains steps.');
        Assert.AreEqual(3, Token.AsArray().Count(), 'Three setup steps.');
    end;

    /// <summary>Each scope note fits the 250-character note limit, so the served text is complete in both languages.</summary>
    [Test]
    procedure ScopeNotesAreServedCompleteInBothLanguages()
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Status Mock", '', true);
        AssertScopeNotesComplete(Execute('Bifrost Language Models', 1033), 'Copilot prompts need an interactive client session.');
        AssertScopeNotesComplete(Execute('Bifrost Language Models', 1039), 'Copilot-fyrirmæli þurfa gagnvirka biðlaralotu.');
    end;

    local procedure AssertScopeNotesComplete(Result: JsonObject; ExpectedLastNote: Text)
    var
        Notes: JsonArray;
        NoteToken: JsonToken;
        NoteText: Text;
        Index: Integer;
    begin
        Assert.IsTrue(Result.Get('notes', NoteToken), 'Detail contains notes.');
        Notes := NoteToken.AsArray();
        Assert.AreEqual(3, Notes.Count(), 'Three scope notes.');
        for Index := 0 to Notes.Count() - 1 do begin
            Notes.Get(Index, NoteToken);
            NoteText := NoteToken.AsValue().AsText();
            Assert.IsTrue(StrLen(NoteText) <= 250, 'A scope note stays within 250 characters.');
            Assert.AreNotEqual('', NoteText, 'A scope note is not empty.');
        end;
        Assert.AreEqual(ExpectedLastNote, NoteText, 'The last scope note is served complete.');
    end;

    /// <summary>A model without an assignment or a default does not configure the caller.</summary>
    [Test]
    procedure NonDefaultModelDoesNotMakeCallerReady()
    var
        Result: JsonObject;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Status Mock", '', false);
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, false);
    end;

    /// <summary>An explicit user assignment works without a default model.</summary>
    [Test]
    procedure AssignedModelIsReady()
    var
        UserSetup: Record "User Setup ori";
        Result: JsonObject;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Status Mock", '', false);
        UserSetup.Init();
        UserSetup."User Security ID" := UserSecurityId();
        if not UserSetup.Get(UserSecurityId()) then
            UserSetup.Insert(false);
        UserSetup."Bifrost Language Model Code" := 'X189';
        UserSetup.Modify(false);
        Result := Execute('Bifrost Language Models', 1033);
        AssertStatus(Result, true);
    end;

    /// <summary>The overview uses the app answer without loading detail arrays.</summary>
    [Test]
    procedure OverviewUsesAppAnswer()
    var
        Result: JsonObject;
        Token: JsonToken;
        EntryToken: JsonToken;
        Entry: JsonObject;
        Found: Boolean;
    begin
        Initialize();
        CreateModel(Enum::"Bifrost LangModel Prov. ori"::"Status Mock", '', true);
        Result := Execute('', 1033);
        Assert.IsTrue(Result.Get('ready', Token), 'Overview contains ready bucket.');
        foreach EntryToken in Token.AsArray() do begin
            Entry := EntryToken.AsObject();
            if TextOf(Entry, 'name') = 'Bifrost Language Models' then begin
                Found := true;
                AssertStatus(Entry, true);
                Assert.IsFalse(Entry.Contains('setupSteps'), 'Overview omits detail arrays.');
            end;
        end;
        Assert.IsTrue(Found, 'Language Models belongs in ready bucket.');
    end;

    /// <summary>The subscriber leaves another app's entry and next action alone.</summary>
    [Test]
    procedure ForeignAppDoesNotReceiveLanguageModelSteps()
    var
        Result: JsonObject;
        Serialized: Text;
    begin
        Initialize();
        Result := Execute('Bifrost Foundation', 1033);
        Result.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('Choose a language model and provider'), 'Never answer for Foundation.');
        Assert.IsFalse(Serialized.Contains('Veldu mállíkan og veitanda'), 'Never answer for Foundation in Icelandic.');
        Assert.AreEqual('Bifrost Foundation', TextOf(Result, 'name'), 'Keep the requested app identity.');
    end;

    /// <summary>Detail uses translated labels in both supported languages.</summary>
    [Test]
    procedure DetailLabelsAreBilingual()
    var
        Result: JsonObject;
        Token: JsonToken;
        Step: JsonObject;
    begin
        Initialize();
        Result := Execute('Bifrost Language Models', 1033);
        Result.Get('setupSteps', Token);
        Token.AsArray().Get(0, Token);
        Step := Token.AsObject();
        Assert.AreEqual('Choose a language model and provider', TextOf(Step, 'name'), 'English step.');
        Result := Execute('Bifrost Language Models', 1039);
        Result.Get('setupSteps', Token);
        Token.AsArray().Get(0, Token);
        Step := Token.AsObject();
        Assert.AreEqual('Veldu mállíkan og veitanda', TextOf(Step, 'name'), 'Icelandic step.');
    end;

    local procedure Initialize()
    var
        Model: Record "Bifrost Language Model ori";
        UserSetup: Record "User Setup ori";
    begin
        // Test-runner rollback restores demo rows. No delete triggers or secret operations.
        Model.DeleteAll(false);
        UserSetup.SetRange("User Security ID", UserSecurityId());
        UserSetup.ModifyAll("Bifrost Language Model Code", '', false);
    end;

    local procedure CreateModel(Provider: Enum "Bifrost LangModel Prov. ori"; BaseUrl: Text[250]; IsDefault: Boolean)
    var
        Model: Record "Bifrost Language Model ori";
    begin
        Model.Init();
        Model.Code := 'X189';
        Model."Chat Provider" := Provider;
        Model.Model := 'x189-mock';
        Model."Base URL" := BaseUrl;
        Model.Default := IsDefault;
        Model.Insert(false);
    end;

    /// <summary>Dispatches Help.Apps.Get in an explicit language; Dispatcher.Execute would always use the tenant default language.</summary>
    local procedure Execute(Subject: Text; WindowsLanguageId: Integer): JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        Request: BigText;
        Response: BigText;
        ContentType: Text[100];
        ResponseText: Text;
        Root: JsonObject;
        Token: JsonToken;
        NoTaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        Request.AddText('{}');
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.Apps.Get", Enum::"Message Version ori"::"1.0", CopyStr(Subject, 1, 250), '', 'text/json', Request, NoTaskId, WindowsLanguageId, MessageId, Response, ContentType, ResponseTime);
        Response.GetSubText(ResponseText, 1);
        Assert.IsTrue(Root.ReadFrom(ResponseText), 'Dispatcher response is JSON.');
        Assert.AreEqual('Success', TextOf(Root, 'status'), ResponseText);
        Root.Get('result', Token);
        exit(Token.AsObject());
    end;

    local procedure AssertStatus(Result: JsonObject; Ready: Boolean)
    var
        Token: JsonToken;
    begin
        Assert.AreEqual('app', TextOf(Result, 'statusSource'), 'App must answer its own status.');
        Assert.IsTrue(Result.Get('ready', Token), 'Status contains ready.');
        Assert.AreEqual(Ready, Token.AsValue().AsBoolean(), 'Ready reflects setup.');
    end;

    local procedure AssertStep(Result: JsonObject; Index: Integer; Code: Text; Completed: Boolean)
    var
        Token: JsonToken;
        Step: JsonObject;
    begin
        Assert.IsTrue(Result.Get('setupSteps', Token), 'Detail contains steps.');
        Token.AsArray().Get(Index, Token);
        Step := Token.AsObject();
        Assert.AreEqual(Code, TextOf(Step, 'code'), 'Step order and code.');
        Step.Get('completed', Token);
        Assert.AreEqual(Completed, Token.AsValue().AsBoolean(), 'Step reads setup.');
        Assert.IsTrue(Step.Contains('pageUrl'), 'Each setup step has an action.');
    end;

    local procedure TextOf(Object: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Object.Get(Name, Token) then
            exit(Token.AsValue().AsText());
    end;
}
