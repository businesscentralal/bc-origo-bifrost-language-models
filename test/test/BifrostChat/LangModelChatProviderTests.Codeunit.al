#pragma warning disable AL0432
namespace Origo.Bifrost.LanguageModels.Test;
using Microsoft.EServices.EDocument;
using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Utilities;
using Origo.Bifrost.LanguageModels;

using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests for the "LangModel Chat Provider ori" implementation of Foundation's "Chat Provider ori". Verifies that the provider resolved from
/// the user's Bifrost Language Model (via GetLangModelProvider) handles each interface call, using the
/// configurable "Mock Bifrost Chat Provider" registered via the test enumextension.
/// </summary>
codeunit 96002 "LangModel Chat Provider Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ChatNotEnabledErrTxt: Label 'Bifrost Chat is not enabled for this user. Set a Language Model Code on your Bifrost User Setup or on your Bifrost Group.', Comment = 'is-IS=Bifröst spjall er ekki virkt fyrir þennan notanda. Stilltu kóða mállíkans í Uppsetningu notanda Bifröst eða á Bifröst hópnum þínum.';

    /// <summary>
    /// Verifies that when no user setup or default role exists, ShowBifrostChat returns false.
    /// </summary>
    [Test]
    procedure GetLangModelProvider_NoSetup_FallsBackToNone()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] When no user setup or default role exists, ShowBifrostChat returns false.
        Initialize();
        DeleteCurrentUserSetup();

        Assert.IsFalse(ChatProvider.IsConfigured(), 'ShowBifrostChat should be false with no setup or default role.');
        Assert.IsFalse(MockProvider.WasIsConfiguredCalled(), 'Mock provider should not be invoked.');
    end;

    /// <summary>
    /// Verifies that an assigned None provider returns false.
    /// </summary>
    [Test]
    procedure GetLangModelProvider_DefaultRole_NoneProvider_ReturnsFalse()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] An assigned None provider returns false.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);
        SetupUserWithRole('DEFAULT');

        Assert.IsFalse(ChatProvider.IsConfigured(), 'ShowBifrostChat should be false when default role has None provider.');
        Assert.IsFalse(MockProvider.WasIsConfiguredCalled(), 'Mock should not be invoked for None provider.');
    end;

    /// <summary>
    /// Verifies that ShowBifrostChat returns true when the role's provider reports configured.
    /// </summary>
    [Test]
    procedure IsConfigured_RoleMock_ConfiguredTrue_ReturnsTrue()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] ShowBifrostChat returns true when the role's provider reports configured.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetIsConfigured(true);

        Assert.IsTrue(ChatProvider.IsConfigured(), 'ShowBifrostChat should return true when mock reports configured.');
        Assert.IsTrue(MockProvider.WasIsConfiguredCalled(), 'IsConfigured should have been called on mock.');
    end;

    /// <summary>
    /// Verifies that ShowBifrostChat returns false when the role's provider reports not configured.
    /// </summary>
    [Test]
    procedure IsConfigured_RoleMock_ConfiguredFalse_ReturnsFalse()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] ShowBifrostChat returns false when the role's provider reports not configured.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetIsConfigured(false);

        Assert.IsFalse(ChatProvider.IsConfigured(), 'ShowBifrostChat should return false when mock reports not configured.');
        Assert.IsTrue(MockProvider.WasIsConfiguredCalled(), 'IsConfigured should have been called on mock.');
    end;

    /// <summary>
    /// Verifies that BuildConfigJson enriches the provider config with metadata fields.
    /// </summary>
    [Test]
    procedure BuildConfigJson_RoleMock_ReturnsMockConfigWithEnrichedFields()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ConfigJson: JsonObject;
        ConfigText: Text;
        Token: JsonToken;
    begin
        // [SCENARIO] BuildConfigJson enriches the provider config with metadata fields.
        Initialize();
        SetRequestDebugModeOverride(false);

        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetConfigJson('{"apiKey":"abc","model":"mock-model"}');

        ConfigText := ChatProvider.BuildConfigJson();
        Assert.IsTrue(ConfigJson.ReadFrom(ConfigText), 'Should return valid JSON.');
        Assert.IsTrue(MockProvider.WasBuildConfigCalled(), 'BuildConfigJson should have been called on mock.');

        // Provider base fields preserved
        ConfigJson.Get('apiKey', Token);
        Assert.AreEqual('abc', Token.AsValue().AsText(), 'apiKey should be preserved.');
        ConfigJson.Get('model', Token);
        Assert.AreEqual('mock-model', Token.AsValue().AsText(), 'model should be preserved.');

        // Enriched fields
        ConfigJson.Get('debug', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'debug should be false.');
        ConfigJson.Get('hasServiceKey', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'hasServiceKey from mock is false.');
        ConfigJson.Get('canManageServiceKey', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'canManageServiceKey from mock is false.');
        ConfigJson.Get('requiresApiKey', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'requiresApiKey from mock is true.');
        ConfigJson.Get('apiKeyLabel', Token);
        Assert.AreEqual('API Key', Token.AsValue().AsText(), 'apiKeyLabel from mock.');
        ConfigJson.Get('supportsToolLoop', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'supportsToolLoop from mock is true.');
    end;

    /// <summary>
    /// Verifies that none provider returns disabled config.
    /// </summary>
    [Test]
    procedure BuildConfigJson_NoneProvider_ReturnsDisabledFlag()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        ConfigJson: JsonObject;
        DisabledToken: JsonToken;
    begin
        // [SCENARIO] None provider returns disabled config.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);
        SetupUserWithRole('DEFAULT');

        Assert.IsTrue(ConfigJson.ReadFrom(ChatProvider.BuildConfigJson()), 'Config should be valid JSON.');
        Assert.IsTrue(ConfigJson.Get('disabled', DisabledToken), 'Should contain disabled field.');
        Assert.IsTrue(DisabledToken.AsValue().AsBoolean(), 'disabled should be true.');
    end;

    /// <summary>
    /// Verifies that SendChatMessage forwards payload and returns provider response.
    /// </summary>
    [Test]
    procedure SendChatMessage_RoleMock_RoundTrips()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        PayloadJson: Text;
        ExpectedResponse: Text;
    begin
        // [SCENARIO] SendChatMessage forwards payload and returns provider response.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        PayloadJson := '{"messages":[{"role":"user","content":"hi"}]}';
        ExpectedResponse := '{"content":"hello back"}';
        MockProvider.SetSendResponse(ExpectedResponse);

        Assert.AreEqual(ExpectedResponse, ChatProvider.SendChatMessage(PayloadJson), 'Should return mock response.');
        Assert.AreEqual(PayloadJson, MockProvider.GetLastSendPayload(), 'Mock should have received the payload.');
    end;

    /// <summary>
    /// Verifies that none provider returns error JSON from SendChatMessage.
    /// </summary>
    [Test]
    procedure SendChatMessage_NoneProvider_ReturnsErrorJson()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
    begin
        // [SCENARIO] None provider returns error JSON from SendChatMessage.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);
        SetupUserWithRole('DEFAULT');

        Assert.IsTrue(ResponseJson.ReadFrom(ChatProvider.SendChatMessage('{}')), 'Response should be valid JSON.');
        Assert.IsTrue(ResponseJson.Get('error', ResponseToken), 'Response should contain error field.');
    end;

    /// <summary>
    /// Verifies that GetAvailableModels populates buffer from role's provider.
    /// </summary>
    [Test]
    procedure GetAvailableModels_RoleMock_PopulatesBuffer()
    var
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] GetAvailableModels populates buffer from role's provider.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetModelCount(3);

        Assert.IsTrue(ChatProvider.GetAvailableModels(TempNameValueBuffer), 'Should return true with models.');
        Assert.AreEqual(3, TempNameValueBuffer.Count(), 'Buffer should contain 3 models.');
    end;

    /// <summary>
    /// Verifies that GetAvailableModels returns false when provider has no models.
    /// </summary>
    [Test]
    procedure GetAvailableModels_RoleMock_NoModels_ReturnsFalse()
    var
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] GetAvailableModels returns false when provider has no models.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetModelCount(0);

        Assert.IsFalse(ChatProvider.GetAvailableModels(TempNameValueBuffer), 'Should return false with no models.');
        Assert.AreEqual(0, TempNameValueBuffer.Count(), 'Buffer should be empty.');
    end;

    /// <summary>
    /// Verifies that a blank Language Model Code disables chat even when a Default model exists.
    /// </summary>
    [Test]
    procedure IsConfigured_BlankCode_IgnoresDefaultModel()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] AC1: a blank Language Model Code disables chat even when a Default model exists.
        Initialize();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetIsConfigured(true);
        MockProvider.SetConfigJson('{"model":"default-model"}');

        Assert.IsFalse(ChatProvider.IsConfigured(), 'ShowBifrostChat should be false when the user has no Language Model Code.');
        Assert.IsFalse(MockProvider.WasIsConfiguredCalled(), 'The Default model provider must not be called.');
        ChatProvider.BuildConfigJson();
        Assert.IsFalse(MockProvider.WasBuildConfigCalled(), 'BuildConfigJson must not call the Default model.');
    end;

    /// <summary>
    /// Verifies that a valid Language Model Code shows chat and sends through that model.
    /// </summary>
    [Test]
    procedure IsConfigured_UserCode_UsesThatModelNotDefault()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] AC2: a valid Language Model Code shows chat and sends through that model.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        CreateRole('USER-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetRoleModel('DEFAULT', 'default-model');
        SetRoleModel('USER-ROLE', 'user-model');
        SetupUserWithRole('USER-ROLE');
        MockProvider.SetIsConfigured(true);
        MockProvider.SetSendResponse('{"content":"ok"}');

        Assert.IsTrue(ChatProvider.IsConfigured(), 'Chat should be shown when the user has a valid Language Model Code.');
        Assert.AreEqual('{"content":"ok"}', ChatProvider.SendChatMessage('{}'), 'Send should return the assigned model response.');
        Assert.AreEqual('user-model', MockProvider.GetLastModel(), 'Send should use the user model, not the Default model.');
    end;

    /// <summary>
    /// Verifies that a code that points at no language model disables chat without an error.
    /// </summary>
    [Test]
    procedure IsConfigured_MissingModel_ReturnsFalse()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] AC3: a code that points at no language model disables chat without an error.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetupUserWithRole('MISSING');
        MockProvider.SetIsConfigured(true);

        Assert.IsFalse(ChatProvider.IsConfigured(), 'ShowBifrostChat should be false when the Language Model Code does not exist.');
        Assert.IsFalse(MockProvider.WasIsConfiguredCalled(), 'A missing model must not fall back to the Default model.');
    end;

    /// <summary>
    /// Verifies that a chat send while resolution fails returns the not-enabled error, not the Default model.
    /// </summary>
    [Test]
    procedure SendChatMessage_BlankCode_ReturnsNotEnabledError()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
    begin
        // [SCENARIO] AC4: a chat send while resolution fails returns the not-enabled error, not the Default model.
        Initialize();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetSendResponse('{"content":"from-default"}');

        Assert.IsTrue(ResponseJson.ReadFrom(ChatProvider.SendChatMessage('{}')), 'Response should be valid JSON.');
        Assert.IsTrue(ResponseJson.Get('error', ResponseToken), 'Response should contain error field.');
        Assert.AreEqual(ChatNotEnabledErr(), ResponseToken.AsValue().AsText(), 'Error should say chat is not enabled for this user.');
        Assert.IsFalse(MockProvider.WasSendChatMessageCalled(), 'The Default model must not receive the chat send.');
    end;

    /// <summary>
    /// Verifies that tool-result continuation while resolution fails returns the not-enabled error.
    /// </summary>
    [Test]
    procedure ContinueWithToolResults_BlankCode_ReturnsNotEnabledError()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
    begin
        // [SCENARIO] AC4: tool-result continuation while resolution fails returns the not-enabled error.
        Initialize();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetContinueResponse('{"type":"reply","reply":"from-default"}');

        Assert.IsTrue(ResponseJson.ReadFrom(ChatProvider.ContinueWithToolResults('{}', '[]')), 'Response should be valid JSON.');
        Assert.IsTrue(ResponseJson.Get('error', ResponseToken), 'Response should contain error field.');
        Assert.AreEqual(ChatNotEnabledErr(), ResponseToken.AsValue().AsText(), 'Error should say chat is not enabled for this user.');
        Assert.IsFalse(MockProvider.WasContinueWithToolResultsCalled(), 'The Default model must not receive the continuation.');
    end;

    /// <summary>
    /// Verifies that the language model card Try It still works for a user with no code.
    /// </summary>
    [Test]
    procedure TryIt_BlankUserCode_UsesTestContextModel()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
    begin
        // [SCENARIO] AC5: the language model card Try It still works for a user with no code.
        Initialize();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        CreateRole('TRY-MODEL', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetRoleModel('DEFAULT', 'default-model');
        SetRoleModel('TRY-MODEL', 'try-model');
        TestCtx.SetLanguageModel('TRY-MODEL');
        MockProvider.SetIsConfigured(true);
        MockProvider.SetSendResponse('{"content":"try-it"}');

        Assert.IsTrue(ChatProvider.IsConfigured(), 'Try It should enable chat without a user Language Model Code.');
        Assert.AreEqual('{"content":"try-it"}', ChatProvider.SendChatMessage('{}'), 'Try It send should return the test model response.');
        Assert.AreEqual('try-model', MockProvider.GetLastModel(), 'Try It should use the card model, not the Default model.');
        TestCtx.ClearLanguageModel();
    end;

    /// <summary>
    /// Verifies that LLM.Prompt.Complete resolution still uses the Default model when the user has no code.
    /// </summary>
    [Test]
    procedure GetLangModelProviderWithModel_BlankCode_UsesDefaultModel()
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] AC6: LLM.Prompt.Complete resolution still uses the Default model when the user has no code.
        Initialize();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetIsConfigured(true);

        ChatProvider.GetLangModelProviderWithModel(BifrostLanguageModel);
        Assert.AreEqual('DEFAULT', BifrostLanguageModel.Code, 'Prompt completion should resolve the Default model.');
        Assert.IsFalse(ChatProvider.IsConfigured(), 'Chat stays disabled for the same user.');
        Assert.IsFalse(MockProvider.WasIsConfiguredCalled(), 'The chat IsConfigured path must not call the Default model.');
    end;

    /// <summary>
    /// Verifies that user's explicit role takes precedence over the default role.
    /// </summary>
    [Test]
    procedure GetLangModelProvider_UserRole_TakesPrecedenceOverDefault()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] User's explicit role takes precedence over the default role.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);
        CreateRole('USER-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetupUserWithRole('USER-ROLE');
        MockProvider.SetIsConfigured(true);

        Assert.IsTrue(ChatProvider.IsConfigured(), 'User role should take precedence over default.');
        Assert.IsTrue(MockProvider.WasIsConfiguredCalled(), 'Mock should be invoked via user role.');
    end;

    /// <summary>
    /// Verifies that ContinueWithToolResults forwards state and results to the provider.
    /// </summary>
    [Test]
    procedure ContinueWithToolResults_RoleMock_DelegatesToMock()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ConversationState: Text;
        ToolResults: Text;
        ExpectedResponse: Text;
    begin
        // [SCENARIO] ContinueWithToolResults forwards state and results to the provider.
        Initialize();
        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        ConversationState := '{"internal":"state-blob"}';
        ToolResults := '[{"id":"call_1","name":"get_record","result":"{}","isError":false}]';
        ExpectedResponse := '{"type":"reply","reply":"Done."}';
        MockProvider.SetContinueResponse(ExpectedResponse);

        Assert.AreEqual(ExpectedResponse, ChatProvider.ContinueWithToolResults(ConversationState, ToolResults), 'Should return mock continue response.');
        Assert.IsTrue(MockProvider.WasContinueWithToolResultsCalled(), 'ContinueWithToolResults should have been called.');
        Assert.AreEqual(ConversationState, MockProvider.GetLastConversationState(), 'Mock should receive conversation state.');
        Assert.AreEqual(ToolResults, MockProvider.GetLastToolResultsJson(), 'Mock should receive tool results.');
    end;

    /// <summary>
    /// Verifies that none provider returns error JSON from ContinueWithToolResults.
    /// </summary>
    [Test]
    procedure ContinueWithToolResults_NoneProvider_ReturnsErrorJson()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
    begin
        // [SCENARIO] None provider returns error JSON from ContinueWithToolResults.
        Initialize();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);
        SetupUserWithRole('DEFAULT');

        Assert.IsTrue(ResponseJson.ReadFrom(ChatProvider.ContinueWithToolResults('{}', '[]')), 'Response should be valid JSON.');
        Assert.IsTrue(ResponseJson.Get('error', ResponseToken), 'Response should contain error field.');
    end;

    /// <summary>
    /// Verifies that BuildConfigJson reflects debug mode from setup.
    /// </summary>
    [Test]
    procedure BuildConfigJson_DebugMode_IncludesDebugTrue()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ConfigJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] BuildConfigJson reflects debug mode from setup.
        Initialize();
        SetRequestDebugModeOverride(true);

        SetupUserWithRole('MOCK-ROLE');
        CreateRole('MOCK-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        MockProvider.SetConfigJson('{"model":"x"}');

        Assert.IsTrue(ConfigJson.ReadFrom(ChatProvider.BuildConfigJson()), 'Should return valid JSON.');
        ConfigJson.Get('debug', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'debug should be true when Request Debug Mode is on.');
    end;

    /// <summary>
    /// Verifies that BuildConfigJson includes the role's skill blob as contextSkill.
    /// </summary>
    [Test]
    procedure BuildConfigJson_RoleWithSkill_IncludesContextSkill()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ConfigJson: JsonObject;
        Token: JsonToken;
        SkillText: Text;
    begin
        // [SCENARIO] BuildConfigJson includes the role's skill blob as contextSkill
        Initialize();
        SetRequestDebugModeOverride(false);

        SkillText := '# Test Skill' + '\n' + 'Use search_tables before guessing.';
        CreateRoleWithSkill('SKILL-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock, SkillText);
        SetupUserWithRole('SKILL-ROLE');
        MockProvider.SetConfigJson('{"model":"test"}');

        Assert.IsTrue(ConfigJson.ReadFrom(ChatProvider.BuildConfigJson()), 'Should return valid JSON.');
        Assert.IsTrue(ConfigJson.Get('contextSkill', Token), 'Config should contain contextSkill.');
        Assert.AreEqual(SkillText, Token.AsValue().AsText(), 'contextSkill should match stored skill text.');
    end;

    /// <summary>
    /// Verifies that BuildConfigJson omits contextSkill when role has no skill blob.
    /// </summary>
    [Test]
    procedure BuildConfigJson_RoleWithoutSkill_NoContextSkill()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        ConfigJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] BuildConfigJson omits contextSkill when role has no skill blob
        Initialize();
        SetRequestDebugModeOverride(false);

        CreateRole('EMPTY-ROLE', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetupUserWithRole('EMPTY-ROLE');
        MockProvider.SetConfigJson('{"model":"test"}');

        Assert.IsTrue(ConfigJson.ReadFrom(ChatProvider.BuildConfigJson()), 'Should return valid JSON.');
        Assert.IsFalse(ConfigJson.Get('contextSkill', Token), 'Config should not contain contextSkill when skill is empty.');
    end;

    /// <summary>
    /// Verifies that BuildConfigJson omits contextSkill when user has no setup record.
    /// </summary>
    [Test]
    procedure BuildConfigJson_NoUserSetup_NoContextSkill()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        ConfigJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] BuildConfigJson omits contextSkill when user has no setup record
        Initialize();
        SetRequestDebugModeOverride(false);

        DeleteCurrentUserSetup();
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::None);

        Assert.IsTrue(ConfigJson.ReadFrom(ChatProvider.BuildConfigJson()), 'Should return valid JSON.');
        Assert.IsFalse(ConfigJson.Get('contextSkill', Token), 'Config should not contain contextSkill without user setup.');
    end;

    /// <summary>
    /// Verifies that all argument fields reach the provider when SendChatMessage is called.
    /// </summary>
    [Test]
    procedure SendChatMessage_ArgumentFieldsPopulated()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        // [SCENARIO] All argument fields reach the provider when SendChatMessage is called
        Initialize();
        CreateRoleWithConfig('CFG-ROLE', 'https://test.openai.azure.com', 'gpt-4o', '/openai/deployments/gpt-4o/chat/completions?api-version=2024', '/openai/models?api-version=2024', 120, 8192);
        SetupUserWithRole('CFG-ROLE');
        MockProvider.SetSendResponse('{"type":"reply","reply":"ok"}');

        ChatProvider.SendChatMessage('{"messages":[]}');

        Assert.AreEqual('https://test.openai.azure.com', MockProvider.GetLastBaseUrl(), 'Base URL not passed.');
        Assert.AreEqual('gpt-4o', MockProvider.GetLastModel(), 'Model not passed.');
        Assert.AreEqual('/openai/deployments/gpt-4o/chat/completions?api-version=2024', MockProvider.GetLastChatPath(), 'Chat Path not passed.');
        Assert.AreEqual('/openai/models?api-version=2024', MockProvider.GetLastModelsPath(), 'Models Path not passed.');
        Assert.AreEqual(120000, MockProvider.GetLastTimeoutMs(), 'Timeout Ms not passed (should be seconds * 1000).');
        Assert.AreEqual(8192, MockProvider.GetLastMaxTokens(), 'Max Tokens not passed.');
    end;

    /// <summary>
    /// Verifies that the actual Customer List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_CustomerList_OpensFocus()
    var
        SourceRecord: Record Customer;
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Customer List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."No." := 'X57-CUSTOMERLIST';
        SourceRecord.Name := 'X57 Customer List context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::Customer, SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."No.", SourceRecord.Name));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Incoming Documents chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_IncomingDocuments_OpensFocus()
    var
        SourceRecord: Record "Incoming Document";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Incoming Documents";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Entry No." := 2147483000;
        SourceRecord.Description := 'X57 Incoming Documents context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Incoming Document", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord.TableCaption(), SourceRecord."Entry No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Item List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_ItemList_OpensFocus()
    var
        SourceRecord: Record Item;
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Item List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."No." := 'X57-ITEMLIST';
        SourceRecord.Description := 'X57 Item List context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::Item, SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."No.", SourceRecord.Description));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Purchase Credit Memos chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_PurchaseCreditMemos_OpensFocus()
    var
        SourceRecord: Record "Purchase Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Purchase Credit Memos";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::"Credit Memo";
        SourceRecord."No." := 'X57-PURCHASECRED';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Purchase Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Purchase Invoices chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_PurchaseInvoices_OpensFocus()
    var
        SourceRecord: Record "Purchase Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Purchase Invoices";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Invoice;
        SourceRecord."No." := 'X57-PURCHASEINVO';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Purchase Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Purchase Orders chat action opens Foundation's focus for a selected source record.
    /// Preserves the legacy header-table/line-SystemId mapping; does not prove valid header context.
    /// </summary>
    [Test]
    procedure OpenRecordChat_PurchaseOrders_OpensFocus()
    var
        SourceRecord: Record "Purchase Line";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Purchase Orders";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Order;
        SourceRecord."No." := 'X57-ITEM-ORDER';
        SourceRecord."Document No." := 'X57-DOC-ORDER';
        SourceRecord."Line No." := 10000;
        SourceRecord.Description := 'X57 Purchase Orders context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Purchase Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Purchase Quotes chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_PurchaseQuotes_OpensFocus()
    var
        SourceRecord: Record "Purchase Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Purchase Quotes";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Quote;
        SourceRecord."No." := 'X57-PURCHASEQUOT';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Purchase Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Purchase Return Orders chat action opens Foundation's focus for a selected source record.
    /// Preserves the legacy header-table/line-SystemId mapping; does not prove valid header context.
    /// </summary>
    [Test]
    procedure OpenRecordChat_PurchaseReturnOrders_OpensFocus()
    var
        SourceRecord: Record "Purchase Line";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Purchase Return Orders";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::"Return Order";
        SourceRecord."No." := 'X57-ITEM-RETURN';
        SourceRecord."Document No." := 'X57-DOC-RETURN';
        SourceRecord."Line No." := 10000;
        SourceRecord.Description := 'X57 Purchase Return Orders context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Purchase Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Sales Credit Memos chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SalesCreditMemos_OpensFocus()
    var
        SourceRecord: Record "Sales Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Sales Credit Memos";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::"Credit Memo";
        SourceRecord."No." := 'X57-SALESCREDITM';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Sales Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Sales Invoice List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SalesInvoiceList_OpensFocus()
    var
        SourceRecord: Record "Sales Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Sales Invoice List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Invoice;
        SourceRecord."No." := 'X57-SALESINVOICE';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Sales Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Sales Order List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SalesOrderList_OpensFocus()
    var
        SourceRecord: Record "Sales Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Sales Order List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Order;
        SourceRecord."No." := 'X57-SALESORDERLI';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Sales Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Sales Quotes chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SalesQuotes_OpensFocus()
    var
        SourceRecord: Record "Sales Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Sales Quotes";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::Quote;
        SourceRecord."No." := 'X57-SALESQUOTES';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Sales Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Sales Return Order List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SalesReturnOrderList_OpensFocus()
    var
        SourceRecord: Record "Sales Header";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Sales Return Order List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."Document Type" := SourceRecord."Document Type"::"Return Order";
        SourceRecord."No." := 'X57-SALESRETURNO';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::"Sales Header", SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."Document Type", SourceRecord."No."));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that the actual Vendor List chat action opens Foundation's focus for a selected source record.
    /// Asserts original forwarded arguments after the setter returns and traps the real focus.
    /// </summary>
    [Test]
    procedure OpenRecordChat_VendorList_OpensFocus()
    var
        SourceRecord: Record Vendor;
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Vendor List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: forwarding assertions do not inspect private Foundation state.
        // [GIVEN] A configured mock model and the actual page's record type.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."No." := 'X57-VENDORLIST';
        SourceRecord.Name := 'X57 Vendor List context';
        SourceRecord.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        Assert.IsTrue(SourcePage.ori_BifrostChat.Visible(), 'Configured chat action must be visible.');
        // [WHEN] The source page invokes its real extended action.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] A real Chat Focus page is trapped; Close would fail if no page opened.
        AssertCapturedContext(ContextSpy, Database::Vendor, SourceRecord.SystemId, StrSubstNo('%1 %2', SourceRecord."No.", SourceRecord.Name));
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that an unassigned user does not see the chat action even when a default model exists.
    /// </summary>
    [Test]
    procedure OpenRecordChat_UnassignedUser_HidesAction()
    var
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Customer List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: default model must not enable chat.
        OriginalProvider := InitializeRouting();
        SetupUserWithRole('');
        CreateRole('DEFAULT', true, Enum::"Bifrost LangModel Prov. ori"::Mock);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        Assert.IsFalse(SourcePage.ori_BifrostChat.Visible(), 'Default model must not enable interactive chat.');
        AssertNoContextCaptured(ContextSpy);
        SourcePage.Close();
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that a missing assigned model keeps the action hidden.
    /// </summary>
    [Test]
    procedure OpenRecordChat_MissingAssignedModel_HidesAction()
    var
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Customer List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: stale assignment must not enable chat.
        OriginalProvider := InitializeRouting();
        SetupUserWithRole('XPR58-MISSING');
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        Assert.IsFalse(SourcePage.ori_BifrostChat.Visible(), 'Missing assignment must hide interactive chat.');
        AssertNoContextCaptured(ContextSpy);
        SourcePage.Close();
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies that routing an empty current-record context preserves the original focus-opening behavior.
    /// </summary>
    [Test]
    procedure OpenRecordChat_EmptyCurrentRecord_OpensFocus()
    var
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        ContextSpy: Codeunit "LangModel Context Spy ori";
        ChatFocus: TestPage "Chat Focus ori";
        EmptySystemId: Guid;
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // PR57 routing | Time: independent of WorkDate | Risk: blank values must not become stale context.
        OriginalProvider := InitializeRouting();
        BindSubscription(ContextSpy);
        ChatFocus.Trap();
        ChatProvider.OpenRecordChat(0, EmptySystemId, '');
        AssertCapturedContext(ContextSpy, 0, EmptySystemId, '');
        ChatFocus.Close();
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies two actual customer actions capture fresh identities and captions without stale values.
    /// </summary>
    [Test]
    procedure OpenRecordChat_SequentialCustomers_FreshContext()
    var
        FirstCustomer: Record Customer;
        SecondCustomer: Record Customer;
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Customer List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [GIVEN] Two distinct selected customers and one local bound fixture.
        OriginalProvider := InitializeRouting();
        FirstCustomer.Init();
        FirstCustomer."No." := 'X57-FIRST';
        FirstCustomer.Name := 'X57 first caption';
        FirstCustomer.Insert(false);
        SecondCustomer.Init();
        SecondCustomer."No." := 'X57-SECOND';
        SecondCustomer.Name := 'X57 second caption';
        SecondCustomer.Insert(false);
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(FirstCustomer);
        // [WHEN] The first actual action opens the real focus.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        AssertCapturedContext(ContextSpy, Database::Customer, FirstCustomer.SystemId, StrSubstNo('%1 %2', FirstCustomer."No.", FirstCustomer.Name));
        ChatFocus.Close();
        ContextSpy.Reset();
        SourcePage.GoToRecord(SecondCustomer);
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] Only the second record's identity and caption are observed after reset.
        AssertCapturedContext(ContextSpy, Database::Customer, SecondCustomer.SystemId, StrSubstNo('%1 %2', SecondCustomer."No.", SecondCustomer.Name));
        ChatFocus.Close();
        SourcePage.Close();
        UnbindSubscription(ContextSpy);
        ContextSpy.Reset();
        FirstCustomer.Delete(false);
        SecondCustomer.Delete(false);
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies normal focus opening with no bound observer, preserving unconditional page execution.
    /// </summary>
    [Test]
    procedure OpenRecordChat_NoBoundObserver_OpensFocus()
    var
        SourceRecord: Record Customer;
        SourcePage: TestPage "Customer List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [GIVEN] No observer is bound in this test's local scope.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."No." := 'X57-NO-SPY';
        SourceRecord.Name := 'X57 normal focus';
        SourceRecord.Insert(false);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        // [WHEN] The real action runs without a fixture.
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        // [THEN] Close succeeds only if the actual focus opened.
        ChatFocus.Close();
        SourcePage.Close();
        SourceRecord.Delete(false);
        RestoreRouting(OriginalProvider);
    end;

    /// <summary>
    /// Verifies incorrect expected table, identity and caption are rejected after actual action event dispatch.
    /// </summary>
    [Test]
    procedure OpenRecordChat_WrongExpectedContext_IsRejected()
    var
        SourceRecord: Record Customer;
        ContextSpy: Codeunit "LangModel Context Spy ori";
        SourcePage: TestPage "Customer List";
        ChatFocus: TestPage "Chat Focus ori";
        OriginalProvider: Enum "Chat Provider Type ori";
        WrongSystemId: Guid;
        ExpectedCaption: Text;
    begin
        // [GIVEN] Actual event dispatch from a selected customer, never a direct subscriber invocation.
        OriginalProvider := InitializeRouting();
        SourceRecord.Init();
        SourceRecord."No." := 'X57-CONTROL';
        SourceRecord.Name := 'X57 control caption';
        SourceRecord.Insert(false);
        ExpectedCaption := StrSubstNo('%1 %2', SourceRecord."No.", SourceRecord.Name);
        WrongSystemId := CreateGuid();
        BindSubscription(ContextSpy);
        SourcePage.OpenView();
        SourcePage.GoToRecord(SourceRecord);
        ChatFocus.Trap();
        SourcePage.ori_BifrostChat.Invoke();
        ChatFocus.Close();
        AssertCapturedContext(ContextSpy, Database::Customer, SourceRecord.SystemId, ExpectedCaption);
        // Expected assertion errors roll back uncommitted database changes.
        // Finish the real page and customer lifecycle before testing captured values.
        SourcePage.Close();
        UnbindSubscription(ContextSpy);
        SourceRecord.Delete(false);
        RestoreRouting(OriginalProvider);
        // [WHEN] Each expected value is independently wrong.
        asserterror AssertCapturedContext(ContextSpy, Database::Vendor, SourceRecord.SystemId, ExpectedCaption);
        Assert.ExpectedError('Forwarded table must match the original action.');
        asserterror AssertCapturedContext(ContextSpy, Database::Customer, WrongSystemId, ExpectedCaption);
        Assert.ExpectedError('Forwarded SystemId must match the selected record.');
        asserterror AssertCapturedContext(ContextSpy, Database::Customer, SourceRecord.SystemId, 'X57 wrong caption');
        Assert.ExpectedError('Forwarded caption must match the original action.');
        // [THEN] Negative assertions did not change the captured values.
        AssertCapturedContext(ContextSpy, Database::Customer, SourceRecord.SystemId, ExpectedCaption);
        ContextSpy.Reset();
    end;

    local procedure AssertCapturedContext(var ContextSpy: Codeunit "LangModel Context Spy ori"; ExpectedTableId: Integer; ExpectedSystemId: Guid; ExpectedCaption: Text)
    var
        Count: Integer;
        TableId: Integer;
        RecordSystemId: Guid;
        DataCaption: Text;
    begin
        ContextSpy.ReadCapture(Count, TableId, RecordSystemId, DataCaption);
        Assert.AreEqual(1, Count, 'Exactly one setter-return event must be observed.');
        Assert.AreEqual(ExpectedTableId, TableId, 'Forwarded table must match the original action.');
        Assert.AreEqual(ExpectedSystemId, RecordSystemId, 'Forwarded SystemId must match the selected record.');
        Assert.AreEqual(ExpectedCaption, DataCaption, 'Forwarded caption must match the original action.');
    end;

    local procedure AssertNoContextCaptured(var ContextSpy: Codeunit "LangModel Context Spy ori")
    var
        Count: Integer;
        TableId: Integer;
        RecordSystemId: Guid;
        EmptySystemId: Guid;
        DataCaption: Text;
    begin
        ContextSpy.ReadCapture(Count, TableId, RecordSystemId, DataCaption);
        Assert.AreEqual(0, Count, 'Page opening with no assigned model must not forward context.');
        Assert.AreEqual(0, TableId, 'Uncaptured table must stay empty.');
        Assert.AreEqual(EmptySystemId, RecordSystemId, 'Uncaptured SystemId must stay empty.');
        Assert.AreEqual('', DataCaption, 'Uncaptured caption must stay empty.');
    end;

    local procedure InitializeRouting() OriginalProvider: Enum "Chat Provider Type ori"
    var
        BifrostSetup: Record "Setup ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        Initialize();
        if not BifrostSetup.Get() then begin
            BifrostSetup.Init();
            BifrostSetup.Insert(true);
        end;
        OriginalProvider := BifrostSetup."Chat Provider Type";
        BifrostSetup."Chat Provider Type" := Enum::"Chat Provider Type ori"::LanguageModels;
        BifrostSetup.Modify(false);
        CreateRole('XPR58-CHAT', false, Enum::"Bifrost LangModel Prov. ori"::Mock);
        SetupUserWithRole('XPR58-CHAT');
        MockProvider.SetIsConfigured(true);
        MockProvider.SetConfigJson('{}');
    end;

    local procedure RestoreRouting(OriginalProvider: Enum "Chat Provider Type ori")
    var
        BifrostSetup: Record "Setup ori";
    begin
        BifrostSetup.Get();
        BifrostSetup."Chat Provider Type" := OriginalProvider;
        BifrostSetup.Modify(false);
    end;

    /// <summary>
    /// Verifies that completion resolution returns None and clears a stale output when no model exists.
    /// </summary>
    [Test]
    procedure GetLangModelProviderWithModel_NoModels_ReturnsNone()
    var
        ResolvedModel: Record "Bifrost Language Model ori";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        ChatProvider: Codeunit "LangModel Chat Provider ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        // PR57 isolation | Time: independent of WorkDate | Risk: stale output and default lookup.
        Initialize();
        DeleteCurrentUserSetup();
        ResolvedModel.Code := 'STALE';
        Provider := ChatProvider.GetLangModelProviderWithModel(ResolvedModel);
        Assert.AreEqual('', ResolvedModel.Code, 'No model must clear the output record.');
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::IsConfigured;
        Provider.Execute(TempArgument);
        Assert.IsFalse(TempArgument."Result Boolean", 'None provider must remain unconfigured.');
    end;

    local procedure Initialize()
    var
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
        TestSetupEvents: Codeunit "LangModel Test Setup Events";
    begin
        MockProvider.Reset();
        TestCtx.ClearLanguageModel();
        TestSetupEvents.Reset();
        DeleteAllRoles();
    end;

    local procedure ChatNotEnabledErr(): Text
    begin
        exit(ChatNotEnabledErrTxt);
    end;

    local procedure SetRoleModel(RoleCode: Code[20]; Model: Text[100])
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        BifrostLanguageModel.Get(RoleCode);
        BifrostLanguageModel.Model := Model;
        BifrostLanguageModel.Modify(true);
    end;

    local procedure SetRequestDebugModeOverride(Value: Boolean)
    var
        TestSetupEvents: Codeunit "LangModel Test Setup Events";
    begin
        TestSetupEvents.SetRequestDebugModeOverride(Value);
    end;

    local procedure SetupUserWithRole(RoleCode: Code[20])
    var
        BifrostUserSetup: Record "User Setup ori";
    begin
        if not BifrostUserSetup.Get(UserSecurityId()) then begin
            BifrostUserSetup.Init();
            BifrostUserSetup."User Security ID" := UserSecurityId();
            BifrostUserSetup.Insert(true);
        end;
        BifrostUserSetup."Bifrost Language Model Code" := RoleCode;
        BifrostUserSetup.Modify(true);
    end;

    local procedure CreateRole(RoleCode: Code[20]; IsDefault: Boolean; Provider: Enum "Bifrost LangModel Prov. ori")
    begin
        CreateRoleWithSkill(RoleCode, IsDefault, Provider, '');
    end;

    local procedure CreateRoleWithSkill(RoleCode: Code[20]; IsDefault: Boolean; Provider: Enum "Bifrost LangModel Prov. ori"; SkillText: Text)
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        if BifrostLanguageModel.Get(RoleCode) then
            BifrostLanguageModel.Delete(true);
        BifrostLanguageModel.Init();
        BifrostLanguageModel.Code := RoleCode;
        BifrostLanguageModel.Default := IsDefault;
        BifrostLanguageModel."Chat Provider" := Provider;
        if SkillText <> '' then
            BifrostLanguageModel.SetSkill(SkillText);
        BifrostLanguageModel.Insert(true);
    end;

    local procedure CreateRoleWithConfig(RoleCode: Code[20]; BaseUrl: Text; Model: Text; ChatPath: Text; ModelsPath: Text; TimeoutSec: Integer; MaxTokens: Integer)
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        if BifrostLanguageModel.Get(RoleCode) then
            BifrostLanguageModel.Delete(true);
        BifrostLanguageModel.Init();
        BifrostLanguageModel.Code := RoleCode;
        BifrostLanguageModel."Chat Provider" := Enum::"Bifrost LangModel Prov. ori"::Mock;
        BifrostLanguageModel."Base URL" := CopyStr(BaseUrl, 1, MaxStrLen(BifrostLanguageModel."Base URL"));
        BifrostLanguageModel.Model := CopyStr(Model, 1, MaxStrLen(BifrostLanguageModel.Model));
        BifrostLanguageModel."Chat Path" := CopyStr(ChatPath, 1, MaxStrLen(BifrostLanguageModel."Chat Path"));
        BifrostLanguageModel."Models Path" := CopyStr(ModelsPath, 1, MaxStrLen(BifrostLanguageModel."Models Path"));
        BifrostLanguageModel."Timeout Seconds" := TimeoutSec;
        BifrostLanguageModel."Max Tokens" := MaxTokens;
        BifrostLanguageModel.Insert(true);
    end;

    local procedure DeleteCurrentUserSetup()
    var
        BifrostUserSetup: Record "User Setup ori";
    begin
        if BifrostUserSetup.Get(UserSecurityId()) then
            BifrostUserSetup.Delete(true);
    end;

    local procedure DeleteAllRoles()
    var
        BifrostLanguageModel: Record "Bifrost Language Model ori";
    begin
        BifrostLanguageModel.DeleteAll(true);
    end;
}
