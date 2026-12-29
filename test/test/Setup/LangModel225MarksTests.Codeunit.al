namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests the mandatory marks on the language model card, the lookup in Model and the Azure OpenAI addresses when Chat Path
/// and Models Path are empty or filled (language-models#225). Chat posts are answered by LLM 100 HTTP Mock.
/// Every other outbound request is blocked.
/// </summary>
codeunit 96184 "LangModel 225 Marks Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Assert: Codeunit "Library Assert";
        ShownMessage: Text;
        BaseUrlTok: Label 'https://x225.test.local', Locked = true;
        DefaultChatUrlTok: Label 'https://x225.test.local/openai/deployments/x225-deployment/chat/completions?api-version=2024-12-01-preview', Locked = true;
        DeploymentTok: Label 'x225-deployment', Locked = true;
        ModelsPathTok: Label '/openai/v1/models?api-version=x225', Locked = true;
        NoListEnuTok: Label 'No list of models is available because Models Path is empty. Type the name of the deployment in Model.', Locked = true;
        NoListIslTok: Label 'Enginn listi yfir líkön er tiltækur því að reiturinn Líkanaslóð er auður. Sláðu inn heiti uppsetningarinnar í reitinn Líkan.', Locked = true;
        PayloadTok: Label '{"messages":[{"role":"user","content":"hello"}]}', Locked = true;
        ReplyTok: Label '{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"done"}}]}', Locked = true;
        ResponsesPathTok: Label '/openai/responses?api-version=2025-04-01-preview', Locked = true;
        StateTok: Label '{"model":"x225-deployment","messages":[{"role":"user","content":"hello"},{"role":"assistant","tool_calls":[{"id":"c1","type":"function","function":{"name":"who_am_i","arguments":"{}"}}]}],"input":[{"role":"user","content":"hello"},{"type":"function_call","call_id":"c1","name":"who_am_i","arguments":"{}"}]}', Locked = true;
        ResponsesReplyTok: Label '{"output":[{"type":"message","content":[{"type":"output_text","text":"done"}]}]}', Locked = true;
        TemplatePathTok: Label '/custom/%1/chat/completions?api-version=%2', Locked = true, Comment = '%1 = deployment, %2 = API version';

    [Test]
    procedure Marks_EveryProvider_MatchWhatTheCodeNeeds()
    var
        Provider: Enum "Bifrost LangModel Prov. ori";
        LanguageId: Integer;
    begin
        // [SCENARIO AC1, AC2] Neither path is mandatory for any provider; Base URL and Model are mandatory only without a default in code.
        foreach LanguageId in TestLanguages() do begin
            VerifyMarks(Provider::None, LanguageId, false, false);
            VerifyMarks(Provider::Copilot, LanguageId, false, false);
            VerifyMarks(Provider::OpenAI, LanguageId, true, false);
            VerifyMarks(Provider::"Azure OpenAI", LanguageId, true, true);
            VerifyMarks(Provider::"Custom LLM", LanguageId, true, false);
            VerifyMarks(Provider::Anthropic, LanguageId, false, false);
            VerifyMarks(Provider::xAI, LanguageId, false, false);
            VerifyMarks(Provider::Google, LanguageId, false, false);
        end;
    end;

    [Test]
    procedure Marks_ProviderChangedOnCard_FollowsProvider()
    var
        Model: Record "Bifrost Language Model ori";
        Card: TestPage "Bifrost LangModel Card ori";
    begin
        // [SCENARIO AC1] Selecting Azure OpenAI on an open card opens both paths and marks neither.
        CreateModel(Model, Model."Chat Provider"::Anthropic, '', '');
        Card.OpenEdit();
        Card.GoToRecord(Model);
        Assert.IsFalse(Card."Chat Path".Enabled(), 'Chat Path is closed for Anthropic.');

        Card."Chat Provider".SetValue('Azure OpenAI');

        Assert.IsTrue(Card."Chat Path".Enabled(), 'Chat Path is open for Azure OpenAI.');
        Assert.IsTrue(Card."Models Path".Enabled(), 'Models Path is open for Azure OpenAI.');
        Assert.IsFalse(Card."Chat Path".ShowMandatory(), 'Chat Path is optional.');
        Assert.IsFalse(Card."Models Path".ShowMandatory(), 'Models Path is optional.');
        Assert.IsTrue(Card.Model.ShowMandatory(), 'Model is the deployment name and is mandatory.');
        Card.Close();
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TestConnection_AzureEmptyPaths_PassesWithOneRequest()
    var
        Model: Record "Bifrost Language Model ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Card: TestPage "Bifrost LangModel Card ori";
        LanguageId: Integer;
        OriginalLanguage: Integer;
    begin
        // [SCENARIO AC1] Test Connection passes for Azure OpenAI with Base URL, Model and key, after one request to the deployment (#226).
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", '', '');
        OriginalLanguage := GlobalLanguage();
        foreach LanguageId in TestLanguages() do begin
            GlobalLanguage(LanguageId);
            ShownMessage := '';
            Mock.Configure(ReplyTok);
            BindSubscription(Mock);
            Card.OpenEdit();
            Card.GoToRecord(Model);
            Card.TestConnection.Invoke();
            Card.Close();
            UnbindSubscription(Mock);
            Assert.AreEqual(1, Mock.GetCallCount(), 'One request.');
            Assert.AreEqual(DefaultChatUrlTok, Mock.GetUrl(1), 'Address of the deployment.');
            Assert.AreEqual(ByLanguage(LanguageId, 'Connection test passed.', 'Tengipróf tókst.'), ShownMessage, 'Test Connection result.');
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    [Test]
    procedure TestConnection_AzureWithoutBaseUrl_IsRefused()
    var
        Model: Record "Bifrost Language Model ori";
        Card: TestPage "Bifrost LangModel Card ori";
    begin
        // [SCENARIO AC2] Base URL is marked because Azure OpenAI cannot work without it.
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", '', '');
        Model."Base URL" := '';
        Model.Modify(true);
        Card.OpenEdit();
        Card.GoToRecord(Model);

        asserterror Card.TestConnection.Invoke();

        Assert.ExpectedError('Azure OpenAI'); // Only the missing Base URL error names the provider, in both languages.
        Card.Close();
    end;

    [Test]
    procedure Azure_EmptyPaths_CallTheDeployment()
    begin
        // [SCENARIO AC1] Chat, tool continuation and prompt call the chat completions endpoint of the deployment.
        VerifyChatUrls('', '', ReplyTok, DefaultChatUrlTok);
    end;

    [Test]
    procedure Azure_FilledPaths_KeepTheirAddress()
    var
        ExpectedTemplateUrl: Text;
    begin
        // [SCENARIO AC4] Only Chat Path, only Models Path and both filled call the same chat address as before.
        ExpectedTemplateUrl := BaseUrlTok + '/custom/x225-deployment/chat/completions?api-version=2024-12-01-preview';
        VerifyChatUrls(TemplatePathTok, '', ReplyTok, ExpectedTemplateUrl);
        VerifyChatUrls('', ModelsPathTok, ReplyTok, DefaultChatUrlTok);
        VerifyChatUrls(TemplatePathTok, ModelsPathTok, ReplyTok, ExpectedTemplateUrl);
        VerifyChatUrls(ResponsesPathTok, '', ResponsesReplyTok, BaseUrlTok + ResponsesPathTok);
        VerifyChatUrls(ResponsesPathTok, ModelsPathTok, ResponsesReplyTok, BaseUrlTok + ResponsesPathTok);
    end;

    [Test]
    procedure Card_FilledPaths_KeepValuesAndStayOpen()
    begin
        // [SCENARIO AC4] The card keeps stored paths and leaves both fields open.
        VerifyStoredPaths(TemplatePathTok, '');
        VerifyStoredPaths('', ModelsPathTok);
        VerifyStoredPaths(ResponsesPathTok, ModelsPathTok);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure Lookup_AzureEmptyModelsPath_SaysTypeTheDeployment()
    var
        Model: Record "Bifrost Language Model ori";
        LanguageId: Integer;
    begin
        // [SCENARIO AC3] The lookup says that there is no list, sends no request and leaves Model unchanged.
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", ResponsesPathTok, '');
        foreach LanguageId in TestLanguages() do begin
            LookupModel(Model, LanguageId);
            Assert.AreEqual(ByLanguage(LanguageId, NoListEnuTok, NoListIslTok), ShownMessage, 'Lookup message.');
            Assert.AreEqual(DeploymentTok, Model.Model, 'Model is unchanged.');
        end;
    end;

    [Test]
    procedure Lookup_AzureFilledModelsPath_RequestsTheList()
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        AzureProvider: Codeunit "Azure OAI LangModel Prov. ori";
        ProviderBase: Codeunit "LangModel Prov. Base ori";
    begin
        // [SCENARIO AC4] A filled Models Path requests the list from the same address as before, without the new message.
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", '', ModelsPathTok);
        VerifyLookupSendsRequest(Model);
        ProviderBase.BuildModelChatArgument(Model, TempArgument);
        Assert.AreEqual(BaseUrlTok + ModelsPathTok, AzureProvider.GetModelsUrl(TempArgument), 'Models address.');
    end;

    [Test]
    procedure Lookup_OtherProvidersEmptyModelsPath_StillRequestTheList()
    var
        Model: Record "Bifrost Language Model ori";
        Provider: Enum "Bifrost LangModel Prov. ori";
        Providers: List of [Enum "Bifrost LangModel Prov. ori"];
    begin
        // [SCENARIO AC4] The other providers list models without Models Path, so the new message does not apply to them.
        Providers.Add(Provider::OpenAI);
        Providers.Add(Provider::"Custom LLM");
        Providers.Add(Provider::Anthropic);
        Providers.Add(Provider::xAI);
        Providers.Add(Provider::Google);
        foreach Provider in Providers do begin
            CreateModel(Model, Provider, '', '');
            VerifyLookupSendsRequest(Model);
        end;
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    [HandlerFunctions('MessageHandler')]
    procedure Permissions_LanguageModelRole_SeesMarksAndMessage()
    var
        Model: Record "Bifrost Language Model ori";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // [SCENARIO AC1, AC3] A user with the BIFROST LLM permission set gets the same marks and the same message.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST LLM ori');

        VerifyMarks("Bifrost LangModel Prov. ori"::"Azure OpenAI", 1033, true, true);
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", '', '');
        LookupModel(Model, 1033);

        Assert.AreEqual(NoListEnuTok, ShownMessage, 'Lookup message.');
    end;

    local procedure VerifyMarks(Provider: Enum "Bifrost LangModel Prov. ori"; LanguageId: Integer; EndpointMandatory: Boolean; PathsOpen: Boolean)
    var
        Model: Record "Bifrost Language Model ori";
        Card: TestPage "Bifrost LangModel Card ori";
        OriginalLanguage: Integer;
    begin
        CreateModel(Model, Provider, '', '');
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Card.OpenEdit();
        Card.GoToRecord(Model);
        Assert.IsFalse(Card."Chat Path".ShowMandatory(), StrSubstNo('Chat Path mark, %1', Provider));
        Assert.IsFalse(Card."Models Path".ShowMandatory(), StrSubstNo('Models Path mark, %1', Provider));
        Assert.AreEqual(EndpointMandatory, Card."Base URL".ShowMandatory(), StrSubstNo('Base URL mark, %1', Provider));
        Assert.AreEqual(EndpointMandatory, Card.Model.ShowMandatory(), StrSubstNo('Model mark, %1', Provider));
        Assert.AreEqual(PathsOpen, Card."Chat Path".Enabled(), StrSubstNo('Chat Path open, %1', Provider));
        Assert.AreEqual(PathsOpen, Card."Models Path".Enabled(), StrSubstNo('Models Path open, %1', Provider));
        Card.Close();
        GlobalLanguage(OriginalLanguage);
        Model.Delete(true);
    end;

    local procedure VerifyChatUrls(ChatPath: Text; ModelsPath: Text; ProviderReply: Text; ExpectedUrl: Text)
    var
        ProcType: Enum "Bifrost Chat Proc. Type ori";
    begin
        VerifyChatUrl(ProcType::SendChatMessage, ChatPath, ModelsPath, ProviderReply, ExpectedUrl);
        VerifyChatUrl(ProcType::ContinueWithToolResults, ChatPath, ModelsPath, ProviderReply, ExpectedUrl);
        VerifyChatUrl(ProcType::CompletePrompt, ChatPath, ModelsPath, ProviderReply, ExpectedUrl);
    end;

    local procedure VerifyChatUrl(ProcType: Enum "Bifrost Chat Proc. Type ori"; ChatPath: Text; ModelsPath: Text; ProviderReply: Text; ExpectedUrl: Text)
    var
        Model: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ProviderBase: Codeunit "LangModel Prov. Base ori";
        Mock: Codeunit "LLM 100 HTTP Mock";
        Reply: JsonObject;
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", ChatPath, ModelsPath);
        ProviderBase.BuildModelChatArgument(Model, TempArgument);
        TempArgument."Procedure Type" := ProcType;
        TempArgument.SetPayload(PayloadTok);
        if ProcType = ProcType::ContinueWithToolResults then begin
            TempArgument.SetConversationState(StateTok);
            TempArgument.SetToolResults('[{"id":"c1","result":"ok"}]');
        end;
        Provider := Model."Chat Provider";
        Commit(); // The chat bootstrap uses Codeunit.Run, which needs a closed write transaction.
        Mock.Configure(ProviderReply);
        BindSubscription(Mock);
        Provider.Execute(TempArgument);
        UnbindSubscription(Mock);

        Assert.AreEqual(1, Mock.GetCallCount(), StrSubstNo('One request, %1', ProcType));
        Assert.AreEqual(ExpectedUrl, Mock.GetUrl(1), StrSubstNo('Address, %1', ProcType));
        Assert.IsTrue(Reply.ReadFrom(TempArgument.GetResultText()), TempArgument.GetResultText());
        Assert.AreEqual('done', Reply.GetText('reply'), StrSubstNo('Reply, %1', ProcType));
        Model.Delete(true);
    end;

    local procedure VerifyStoredPaths(ChatPath: Text; ModelsPath: Text)
    var
        Model: Record "Bifrost Language Model ori";
        Card: TestPage "Bifrost LangModel Card ori";
    begin
        CreateModel(Model, Model."Chat Provider"::"Azure OpenAI", ChatPath, ModelsPath);
        Card.OpenEdit();
        Card.GoToRecord(Model);
        Assert.IsTrue(Card."Chat Path".Enabled(), 'Chat Path is open.');
        Assert.IsTrue(Card."Models Path".Enabled(), 'Models Path is open.');
        Card."Chat Path".AssertEquals(ChatPath);
        Card."Models Path".AssertEquals(ModelsPath);
        Card.Description.SetValue('x225 edited');
        Card.Close();
        Model.Get(Model.Code);
        Assert.AreEqual('x225 edited', Model.Description, 'The card saved the record.');
        Assert.AreEqual(ChatPath, Model."Chat Path", 'Chat Path is kept.');
        Assert.AreEqual(ModelsPath, Model."Models Path", 'Models Path is kept.');
        Model.Delete(true);
    end;

    local procedure VerifyLookupSendsRequest(var Model: Record "Bifrost Language Model ori")
    var
        Card: TestPage "Bifrost LangModel Card ori";
    begin
        // No MessageHandler is declared, so a message fails the calling test. The blocked request is the proof that a list is requested.
        Commit(); // asserterror rolls back to here, so the model stays.
        Card.OpenEdit();
        Card.GoToRecord(Model);
        asserterror Card.Model.Lookup();
        Assert.ExpectedError('TestHttpRequestPolicy'); // The property name is in the platform error in every language.
        Card.Close();
        Model.Get(Model.Code);
        Assert.AreEqual(DeploymentTok, Model.Model, 'Model is unchanged.');
    end;

    local procedure LookupModel(var Model: Record "Bifrost Language Model ori"; LanguageId: Integer)
    var
        Card: TestPage "Bifrost LangModel Card ori";
        OriginalLanguage: Integer;
    begin
        ShownMessage := '';
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Card.OpenEdit();
        Card.GoToRecord(Model);
        Card.Model.Lookup();
        Card.Close();
        GlobalLanguage(OriginalLanguage);
        Model.Get(Model.Code);
    end;

    local procedure CreateModel(var Model: Record "Bifrost Language Model ori"; Provider: Enum "Bifrost LangModel Prov. ori"; ChatPath: Text; ModelsPath: Text)
    var
        Secrets: Codeunit "LangModel Secrets ori";
        FixtureKey: SecretText;
        FixtureKeyTok: Label 'x225-dummy-fixture', Locked = true;
    begin
        Clear(Model);
        Model.Init();
        Model.Code := CopyStr('X225' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(Model.Code));
        Model.Validate("Chat Provider", Provider);
        Model."Base URL" := BaseUrlTok;
        Model.Model := DeploymentTok;
        Model."Chat Path" := CopyStr(ChatPath, 1, MaxStrLen(Model."Chat Path"));
        Model."Models Path" := CopyStr(ModelsPath, 1, MaxStrLen(Model."Models Path"));
        Model.Insert(true);
        FixtureKey := Format(FixtureKeyTok);
        Secrets.SetUserKey(Model.Code, FixtureKey);
    end;

    local procedure TestLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure ByLanguage(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        ShownMessage := Message;
    end;
}
