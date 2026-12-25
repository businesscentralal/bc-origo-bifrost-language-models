namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Caller guard of the test-only message types (issue #211, audit bifrost-support#86): each Impl refuses a direct call that did
/// not come through Message Task ori, writes nothing, and still works through Dispatcher ori. LM98 Probe ori stays the
/// unguarded diagnostic fixture API (decision of the clarify gate, 20.12.2026).
/// </summary>
codeunit 96180 "LangModel 211 Guard Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>Verifies that Test.LanguageModel.Set refuses a direct call and creates no model.</summary>
    [Test]
    procedure SetImpl_DirectCall_IsRefusedAndWritesNothing()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Message Argument ori" temporary;
        SetImpl: Codeunit "Test LangModel Set Impl";
        Before: Integer;
    begin
        // [SCENARIO] a direct call of the Set Impl without Message Task ori is refused
        Before := LanguageModel.Count();
        NewArgument(TempArgument);
        asserterror SetImpl.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenseErrorText());
        Assert.AreEqual(Before, LanguageModel.Count(), 'No model is written.');
    end;

    /// <summary>Verifies that Test.LanguageModel.Delete refuses a direct call and deletes nothing.</summary>
    [Test]
    procedure DeleteImpl_DirectCall_IsRefusedAndWritesNothing()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Message Argument ori" temporary;
        DeleteImpl: Codeunit "Test LangModel Delete Impl";
        Before: Integer;
    begin
        // [SCENARIO] a direct call of the Delete Impl without Message Task ori is refused
        Before := LanguageModel.Count();
        NewArgument(TempArgument);
        asserterror DeleteImpl.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenseErrorText());
        Assert.AreEqual(Before, LanguageModel.Count(), 'No model is deleted.');
    end;

    /// <summary>Verifies that Test.LanguageModel.Chat refuses a direct call and creates no model.</summary>
    [Test]
    procedure ChatImpl_DirectCall_IsRefusedAndWritesNothing()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Message Argument ori" temporary;
        ChatImpl: Codeunit "Test LangModel Chat Impl";
        Before: Integer;
    begin
        // [SCENARIO] a direct call of the Chat Impl without Message Task ori is refused
        Before := LanguageModel.Count();
        NewArgument(TempArgument);
        asserterror ChatImpl.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenseErrorText());
        Assert.AreEqual(Before, LanguageModel.Count(), 'No model is written.');
    end;

    /// <summary>Verifies that Test.LLM116.Probe refuses a direct call and creates no model.</summary>
    [Test]
    procedure LLM116Probe_DirectCall_IsRefusedAndWritesNothing()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Message Argument ori" temporary;
        Probe: Codeunit "LLM116 Probe ori";
        Before: Integer;
    begin
        // [SCENARIO] a direct call of the LLM116 probe without Message Task ori is refused
        Before := LanguageModel.Count();
        NewArgument(TempArgument);
        asserterror Probe.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenseErrorText());
        Assert.AreEqual(Before, LanguageModel.Count(), 'No model is written.');
    end;

    /// <summary>Verifies that Test.LanguageModel.AskProbe refuses a direct call and writes no response.</summary>
    [Test]
    procedure LM98ProbeImpl_DirectCall_IsRefusedAndWritesNothing()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ProbeImpl: Codeunit "LM98 Probe Impl ori";
    begin
        // [SCENARIO] a direct call of the LM98 probe Impl without Message Task ori is refused
        NewArgument(TempArgument);
        asserterror ProbeImpl.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenseErrorText());
        Assert.AreEqual('', TempArgument.GetResponseText(), 'No response is written.');
    end;

    /// <summary>Verifies the licensed path of Test.LanguageModel.AskProbe through the dispatcher.</summary>
    [Test]
    procedure LM98Probe_ThroughDispatcher_Works()
    var
        ResponseText: Text;
    begin
        // [SCENARIO] the offline tools diagnostic answers when called through Dispatcher ori
        ResponseText := Dispatch("Message Type ori"::"Test.LanguageModel.AskProbe", '{"operation":"tools"}');
        Assert.IsFalse(ResponseText.Contains(LicenseErrorText()), ResponseText);
        Assert.IsTrue(ResponseText.Contains('registryNames'), ResponseText);
    end;

    /// <summary>Verifies the licensed path of Test.LLM116.Probe through the dispatcher.</summary>
    [Test]
    procedure LLM116Probe_ThroughDispatcher_Works()
    var
        ResponseText: Text;
    begin
        // [SCENARIO] the offline cleanup scenario is not refused when called through Dispatcher ori
        ResponseText := Dispatch("Message Type ori"::"Test.LLM116.Probe", '{"scenario":"cleanupForeign"}');
        Assert.IsFalse(ResponseText.Contains(LicenseErrorText()), ResponseText);
    end;

    local procedure NewArgument(var TempArgument: Record "Message Argument ori" temporary)
    begin
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert(true);
    end;

    local procedure LicenseErrorText(): Text
    begin
        if GlobalLanguage() = 1039 then
            exit('Þessi aðgerð krefst gilds leyfis.');
        exit('This operation requires a valid license.');
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; RequestBody: Text) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        MessageVersion: Enum "Message Version ori";
        ResponseContentType: Text[100];
    begin
        RequestContent.AddText(RequestBody);
        Dispatcher.Execute(MessageType, MessageVersion::"1.0", '', '', 'text/json', RequestContent, ResponseContent, ResponseContentType);
        ResponseContent.GetSubText(ResponseText, 1);
    end;
}
