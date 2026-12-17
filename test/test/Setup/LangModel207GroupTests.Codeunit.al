namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>Story 207: the language model code on a Bifrost Group, overridden by the user's own setup.</summary>
codeunit 96178 "LangModel 207 Group Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        UserCodeTok: Label 'T207U', Locked = true;
        GroupCodeTok: Label 'T207G', Locked = true;
        DefaultCodeTok: Label 'T207D', Locked = true;
        OtherGroupTok: Label 'T207X', Locked = true;

    [Test]
    procedure UserCodeWinsOverGroupAndDefault()
    begin
        Initialize();
        SetUserCode(UserCodeTok);
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        AssertResolved(UserCodeTok, Enum::"LangModel Code Source ori"::User);
        Cleanup();
    end;

    [Test]
    procedure AssignedGroupCodeUsedWithoutUserCode()
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        AssertResolved(GroupCodeTok, Enum::"LangModel Code Source ori"::Group);
        Cleanup();
    end;

    [Test]
    procedure AssignedGroupWithoutCodeFallsToDefaultGroup()
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, '');
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        AssertResolved(DefaultCodeTok, Enum::"LangModel Code Source ori"::Default);
        Cleanup();
    end;

    [Test]
    procedure UserWithoutSetupRecordUsesDefaultGroup()
    var
        UserSetup: Record "User Setup ori";
    begin
        Initialize();
        UserSetup.SetRange("User Security ID", UserSecurityId());
        UserSetup.DeleteAll(false);
        SetDefaultGroupCode(DefaultCodeTok);
        AssertResolved(DefaultCodeTok, Enum::"LangModel Code Source ori"::Default);
        Cleanup();
    end;

    [Test]
    procedure NoCodeAnywhereGivesNoneAndChatStaysDisabled()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
    begin
        Initialize();
        AssertResolved('', Enum::"LangModel Code Source ori"::None);
        Assert.IsFalse(ChatProvider.HasLanguageModelAssignment(), 'Chat is not available without a code at any level.');
        Cleanup();
    end;

    [Test]
    procedure ChangesTakeEffectInTheSameSession()
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        AssertResolved(GroupCodeTok, Enum::"LangModel Code Source ori"::Group);
        SetGroupCode(OtherGroupTok, DefaultCodeTok);
        AssertResolved(DefaultCodeTok, Enum::"LangModel Code Source ori"::Group);
        SetUserCode(UserCodeTok);
        AssertResolved(UserCodeTok, Enum::"LangModel Code Source ori"::User);
        SetUserCode('');
        AssignGroup('');
        AssertResolved('', Enum::"LangModel Code Source ori"::None);
        Cleanup();
    end;

    [Test]
    procedure DanglingGroupCodeIsReportedAndDoesNotFallThrough()
    var
        ResolvedRole: Record "Bifrost Language Model ori";
        ChatProvider: Codeunit "LangModel Chat Provider ori";
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        DeleteModel(GroupCodeTok);
        AssertResolved(GroupCodeTok, Enum::"LangModel Code Source ori"::Group);
        ChatProvider.GetLangModelProviderWithModel(ResolvedRole);
        Assert.AreEqual('', ResolvedRole.Code, 'A group code naming a missing model does not fall through to the default group.');
        Cleanup();
    end;

    [Test]
    procedure HeadlessPromptWithoutRoleCodeUsesGroupModel()
    var
        ResolvedRole: Record "Bifrost Language Model ori";
        ChatProvider: Codeunit "LangModel Chat Provider ori";
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        ChatProvider.GetLangModelProviderWithModel(ResolvedRole);
        Assert.AreEqual(GroupCodeTok, ResolvedRole.Code, 'The group model serves a prompt without roleCode.');
        Cleanup();
    end;

    [Test]
    procedure ExplicitRoleCodeBeatsGroupModel()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        // Explicit role code names the Status Mock model: its provider, not the group's Mock, answers.
        Provider := ChatProvider.GetLangModelProvider(DefaultCodeTok);
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::HasExternalEndpoint;
        Provider.Execute(TempArgument);
        Assert.IsFalse(TempArgument."Result Boolean", 'The explicit roleCode wins over the group model.');
        Cleanup();
    end;

    [Test]
    procedure AppStatusFollowsGroupChainThenDefaultModel()
    var
        Result: JsonObject;
        Token: JsonToken;
    begin
        Initialize();
        // Only the Default model exists and is ready: status keeps reporting it.
        DeleteModel(GroupCodeTok);
        Model(DefaultCodeTok, Enum::"Bifrost LangModel Prov. ori"::"Status Mock", true);
        Result := ExecuteStatus(1033);
        Result.Get('ready', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Default model keeps the status ready.');
        // A group code naming an unready model wins over the Default model.
        Model(GroupCodeTok, Enum::"Bifrost LangModel Prov. ori"::Mock, false);
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        Result := ExecuteStatus(1039);
        Result.Get('ready', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'The group model decides before the Default model.');
        Cleanup();
    end;

    [Test]
    procedure WizardViewDoesNotWriteInheritedModelButExplicitSetDoes()
    var
        UserSetup: Record "User Setup ori";
        WizardMgt: Codeunit "LangModel Wizard Mgt ori";
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        Assert.AreEqual(GroupCodeTok, Resolver.Resolve(UserSecurityId(), Source), 'Inherited model is shown.');
        Assert.AreEqual('', WizardMgt.GetUserModel(UserSecurityId()), 'Showing the inherited model writes nothing on the user.');
        UserSetup.Get(UserSecurityId());
        Assert.AreEqual('', UserSetup."Bifrost Language Model Code", 'No override created.');
        WizardMgt.SetUserModel(UserSecurityId(), GroupCodeTok);
        Assert.AreEqual(GroupCodeTok, WizardMgt.GetUserModel(UserSecurityId()), 'The explicit command stores the code even when inherited.');
        Resolver.Resolve(UserSecurityId(), Source);
        Assert.AreEqual(Enum::"LangModel Code Source ori"::User, Source, 'Source is now User.');
        Cleanup();
    end;

    [Test]
    procedure ClearingUserCodeShowsInheritedModelAgain()
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetUserCode(UserCodeTok);
        AssertResolved(UserCodeTok, Enum::"LangModel Code Source ori"::User);
        SetUserCode('');
        AssertResolved(GroupCodeTok, Enum::"LangModel Code Source ori"::Group);
        Cleanup();
    end;

    [Test]
    procedure CompleteWithoutRoleCodeUsesGroupThenDefaultGroupModel()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        Response: JsonObject;
    begin
        Initialize();
        PrepareMock();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        Response := RunComplete('{"prompt":"Hi"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Complete succeeds with the group model.');
        Assert.AreEqual('x207-' + GroupCodeTok, MockProvider.GetLastModel(), 'Complete without roleCode uses the assigned group model.');
        // Without an own group code the default group's model answers.
        SetGroupCode(OtherGroupTok, '');
        Model(DefaultCodeTok, Enum::"Bifrost LangModel Prov. ori"::Mock, false);
        PrepareMock();
        Response := RunComplete('{"prompt":"Hi"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Complete succeeds with the default group model.');
        Assert.AreEqual('x207-' + DefaultCodeTok, MockProvider.GetLastModel(), 'Complete without roleCode falls back to the default group model.');
        Cleanup();
    end;

    [Test]
    procedure CompleteWithRoleCodeBeatsGroupModel()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        Response: JsonObject;
    begin
        Initialize();
        PrepareMock();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        Response := RunComplete('{"prompt":"Hi","roleCode":"' + UserCodeTok + '"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Complete succeeds with the explicit model.');
        Assert.AreEqual('x207-' + UserCodeTok, MockProvider.GetLastModel(), 'An explicit roleCode wins over the group model.');
        Cleanup();
    end;

    [Test]
    procedure AskWithoutRoleCodeUsesGroupThenDefaultGroupModel()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        Response: JsonObject;
    begin
        Initialize();
        PrepareMock();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetDefaultGroupCode(DefaultCodeTok);
        Response := RunAsk('{"question":"Q"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Ask succeeds with the group model.');
        Assert.AreEqual('x207-' + GroupCodeTok, MockProvider.GetLastModel(), 'Ask without roleCode uses the assigned group model.');
        SetGroupCode(OtherGroupTok, '');
        Model(DefaultCodeTok, Enum::"Bifrost LangModel Prov. ori"::Mock, false);
        PrepareMock();
        Response := RunAsk('{"question":"Q"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Ask succeeds with the default group model.');
        Assert.AreEqual('x207-' + DefaultCodeTok, MockProvider.GetLastModel(), 'Ask without roleCode falls back to the default group model.');
        Cleanup();
    end;

    [Test]
    procedure AskWithRoleCodeBeatsGroupModel()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        Response: JsonObject;
    begin
        Initialize();
        PrepareMock();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        Response := RunAsk('{"question":"Q","roleCode":"' + UserCodeTok + '"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'Ask succeeds with the explicit model.');
        Assert.AreEqual('x207-' + UserCodeTok, MockProvider.GetLastModel(), 'An explicit roleCode wins over the group model.');
        Cleanup();
    end;

    [Test]
    procedure StatusIsReadyFromGroupModelWithoutGlobalDefault()
    var
        Result: JsonObject;
        Token: JsonToken;
    begin
        Initialize();
        Model(GroupCodeTok, Enum::"Bifrost LangModel Prov. ori"::"Status Mock", false);
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        Result := ExecuteStatus(1033);
        Result.Get('ready', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'A ready assigned-group model makes the status ready without a global Default model.');
        Result := ExecuteStatus(1039);
        Result.Get('ready', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'The same in Icelandic.');
        Cleanup();
    end;

    [Test]
    procedure StatusIsReadyFromDefaultGroupModelWithoutGlobalDefault()
    var
        Result: JsonObject;
        Token: JsonToken;
    begin
        Initialize();
        SetDefaultGroupCode(DefaultCodeTok);
        Result := ExecuteStatus(1033);
        Result.Get('ready', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'A ready default-group model makes the status ready without a global Default model.');
        Result := ExecuteStatus(1039);
        Result.Get('ready', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'The same in Icelandic.');
        Cleanup();
    end;

    [Test]
    procedure ClearingModelInUserSetupEditorRevealsGroupModel()
    var
        UserSetup: Record "User Setup ori";
        Editor: TestPage "User Setup Editor ori";
        Source: Enum "LangModel Code Source ori";
    begin
        Initialize();
        SetGroupCode(OtherGroupTok, GroupCodeTok);
        AssignGroup(OtherGroupTok);
        SetUserCode(UserCodeTok);
        UserSetup.Get(UserSecurityId());
        Editor.OpenEdit();
        Editor.GoToRecord(UserSetup);
        Assert.AreEqual(UserCodeTok, Editor.EffectiveLanguageModelCode.Value(), 'The own code is effective first.');
        Editor."Bifrost Language Model Code".SetValue('');
        Assert.AreEqual(GroupCodeTok, Editor.EffectiveLanguageModelCode.Value(), 'Clearing the own code through the editor reveals the group model.');
        Assert.AreEqual(Format(Source::Group), Editor.EffectiveLanguageModelSource.Value(), 'The editor names the group as the source.');
        Editor.Close();
        Cleanup();
    end;

    [Test]
    procedure SourceCaptionsAreTranslated()
    var
        Source: Enum "LangModel Code Source ori";
        CurrentLanguage: Integer;
    begin
        CurrentLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Assert.AreEqual('Hópur', Format(Source::Group), 'is-IS group caption.');
        Assert.AreEqual('Sjálfgefið', Format(Source::Default), 'is-IS default caption.');
        GlobalLanguage(1033);
        Assert.AreEqual('Group', Format(Source::Group), 'en-US group caption.');
        Assert.AreEqual('User', Format(Source::User), 'en-US user caption.');
        GlobalLanguage(CurrentLanguage);
        Cleanup();
    end;

    local procedure PrepareMock()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        MockProvider.Reset();
        MockProvider.SetIsConfigured(true);
        MockProvider.SetCompleteResponse('{"text":"mock completion"}');
        MockProvider.EnqueueAnswer('{"type":"reply","reply":"Final."}');
    end;

    local procedure RunComplete(Body: Text): JsonObject
    begin
        exit(RunMessage(Enum::"Message Type ori"::"LLM.Prompt.Complete", Body));
    end;

    local procedure RunAsk(Body: Text): JsonObject
    begin
        exit(RunMessage(Enum::"Message Type ori"::"LLM.Prompt.Ask", Body));
    end;

    local procedure RunMessage(MessageType: Enum "Message Type ori"; Body: Text) Root: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        Request: BigText;
        Response: BigText;
        ContentType: Text[100];
        ResponseText: Text;
        NoTaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        Request.AddText(Body);
        Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', '', 'text/json', Request, NoTaskId, 1033, MessageId, Response, ContentType, ResponseTime);
        Response.GetSubText(ResponseText, 1);
        Assert.IsTrue(Root.ReadFrom(ResponseText), 'Response is JSON: ' + ResponseText);
    end;

    /// <summary>The local runner commits, so each test restores what it touched: models, test groups, the default group code and the caller's user setup.</summary>
    local procedure Cleanup()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        BifrostGroup: Record "Bifrost Group ori";
        UserSetup: Record "User Setup ori";
    begin
        if UserSetup.Get(UserSecurityId()) then begin
            UserSetup."Bifrost Language Model Code" := '';
            UserSetup."Group Code" := '';
            UserSetup.Modify(false);
        end;
        BifrostGroup.SetFilter(Code, 'T207*');
        BifrostGroup.DeleteAll(false);
        BifrostGroup.Reset();
        BifrostGroup.ModifyAll("Bifrost Language Model Code", '', false);
        LanguageModel.SetFilter(Code, 'T207*');
        LanguageModel.DeleteAll(false);
    end;

    local procedure Initialize()
    var
        GroupModel: Record "Bifrost Language Model ori";
        BifrostGroup: Record "Bifrost Group ori";
        UserSetup: Record "User Setup ori";
        GroupResolver: Codeunit "Group Resolver ori";
    begin
        // Test-runner rollback restores rows. No delete triggers or secret operations.
        GroupModel.DeleteAll(false);
        if GroupResolver.GetDefaultGroupCode() = '' then begin
            BifrostGroup.Init();
            BifrostGroup.Code := 'T207DEF';
            BifrostGroup.Name := 'T207DEF';
            BifrostGroup.Default := true;
            BifrostGroup.Insert(false);
        end;
        BifrostGroup.ModifyAll("Bifrost Language Model Code", '', false);
        if not UserSetup.Get(UserSecurityId()) then begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            UserSetup.Insert(false);
        end;
        UserSetup."Bifrost Language Model Code" := '';
        UserSetup."Group Code" := '';
        UserSetup.Modify(false);
        Model(UserCodeTok, Enum::"Bifrost LangModel Prov. ori"::Mock, false);
        Model(GroupCodeTok, Enum::"Bifrost LangModel Prov. ori"::Mock, false);
        Model(DefaultCodeTok, Enum::"Bifrost LangModel Prov. ori"::"Status Mock", false);
    end;

    local procedure Model(ModelCode: Code[20]; Provider: Enum "Bifrost LangModel Prov. ori"; IsDefault: Boolean)
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        if LanguageModel.Get(ModelCode) then
            LanguageModel.Delete(false);
        LanguageModel.Init();
        LanguageModel.Code := ModelCode;
        LanguageModel."Chat Provider" := Provider;
        LanguageModel.Model := CopyStr('x207-' + ModelCode, 1, MaxStrLen(LanguageModel.Model));
        LanguageModel.Default := IsDefault;
        LanguageModel.Insert(false);
    end;

    local procedure DeleteModel(ModelCode: Code[20])
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        if LanguageModel.Get(ModelCode) then
            LanguageModel.Delete(false);
    end;

    local procedure SetUserCode(ModelCode: Code[20])
    var
        UserSetup: Record "User Setup ori";
    begin
        UserSetup.Get(UserSecurityId());
        UserSetup."Bifrost Language Model Code" := ModelCode;
        UserSetup.Modify(false);
    end;

    local procedure AssignGroup(GroupCode: Code[20])
    var
        UserSetup: Record "User Setup ori";
    begin
        UserSetup.Get(UserSecurityId());
        UserSetup."Group Code" := GroupCode;
        UserSetup.Modify(false);
    end;

    local procedure SetGroupCode(GroupCode: Code[20]; ModelCode: Code[20])
    var
        BifrostGroup: Record "Bifrost Group ori";
    begin
        if not BifrostGroup.Get(GroupCode) then begin
            BifrostGroup.Init();
            BifrostGroup.Code := GroupCode;
            BifrostGroup.Name := GroupCode;
            BifrostGroup.Insert(false);
        end;
        BifrostGroup."Bifrost Language Model Code" := ModelCode;
        BifrostGroup.Modify(false);
    end;

    local procedure SetDefaultGroupCode(ModelCode: Code[20])
    var
        BifrostGroup: Record "Bifrost Group ori";
        GroupResolver: Codeunit "Group Resolver ori";
    begin
        BifrostGroup.Get(GroupResolver.GetDefaultGroupCode());
        BifrostGroup."Bifrost Language Model Code" := ModelCode;
        BifrostGroup.Modify(false);
    end;

    local procedure AssertResolved(ExpectedCode: Code[20]; ExpectedSource: Enum "LangModel Code Source ori")
    var
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
    begin
        Assert.AreEqual(ExpectedCode, Resolver.Resolve(UserSecurityId(), Source), 'Resolved code.');
        Assert.AreEqual(ExpectedSource, Source, 'Resolved source.');
    end;

    local procedure ExecuteStatus(WindowsLanguageId: Integer): JsonObject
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
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.Apps.Get", Enum::"Message Version ori"::"1.0", 'Bifrost Language Models', '', 'text/json', Request, NoTaskId, WindowsLanguageId, MessageId, Response, ContentType, ResponseTime);
        Response.GetSubText(ResponseText, 1);
        Assert.IsTrue(Root.ReadFrom(ResponseText), 'Dispatcher response is JSON.');
        Root.Get('result', Token);
        exit(Token.AsObject());
    end;
}
