namespace Origo.Bifrost.LanguageModels;
using Microsoft.Utilities;


using Origo.Bifrost;
using System.Reflection;
using System.Utilities;

/// <summary>
/// Card page for editing an Bifrost Language Model, including its skill content (markdown).
/// Provides an Import Defaults action to fetch skill content from the standard URL.
/// </summary>
page 10035343 "Bifrost LangModel Card ori"
{
    Caption = 'Bifrost Language Model', Comment = 'is-IS=Bifröst mállíkan';
    ContextSensitiveHelpPage = 'bifrost-lang-model-card';
    PageType = Card;
    Extensible = false;
    SourceTable = "Bifrost Language Model ori";
    ApplicationArea = All;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';

                field("Code"; Rec."Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the unique code for this language model.', Comment = 'is-IS=Tilgreinir einkvæman kóða þessa mállíkans.';
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies a description of what this language model does.', Comment = 'is-IS=Tilgreinir lýsingu á því hvað þetta mállíkan gerir.';
                }
                field(Default; Rec.Default)
                {
                    ApplicationArea = All;
                    ToolTip = 'Used by LLM.Prompt.Complete when neither a role code nor a user language model is given. Not used by Bifrost Chat.', Comment = 'is-IS=Notað af LLM.Prompt.Complete þegar hvorki hlutverkskóði né mállíkan notanda er gefið. Ekki notað af Bifröst spjalli.';
                }
                field("Chat Provider"; Rec."Chat Provider")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the chat provider for this language model. None inherits the user-level provider.', Comment = 'is-IS=Tilgreinir spjallveitandann fyrir þetta mállíkan. Ef Enginn er valið gildir veitandi notandans.';

                    trigger OnValidate()
                    begin
                        CurrPage.Update(true);
                    end;
                }
            }
            group(ProviderConfig)
            {
                Caption = 'Provider Configuration', Comment = 'is-IS=Stillingar veitanda';

                field("Base URL"; Rec."Base URL")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the API endpoint URL for this provider.', Comment = 'is-IS=Tilgreinir API-endapunktsslóð fyrir þennan veitanda.';
                    Enabled = HasExternalEndpoint;
                    ShowMandatory = BaseUrlRequired;
                }

                field("Timeout Seconds"; Rec."Timeout Seconds")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the request timeout in seconds. 0 uses the provider default.', Comment = 'is-IS=Tilgreinir tímamörk beiðni í sekúndum. 0 notar sjálfgefið gildi veitanda.';
                    Enabled = HasExternalEndpoint;
                }
                field("Max Tokens"; Rec."Max Tokens")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the maximum number of tokens in the response. 0 uses the provider default.', Comment = 'is-IS=Tilgreinir hámarksfjölda tákna í svari. 0 notar sjálfgefið gildi veitanda.';
                    Enabled = HasExternalEndpoint;
                }
                field("Context Tokens"; Rec."Context Tokens")
                {
                    ApplicationArea = All;
                    BlankZero = true;
                    Enabled = HasExternalEndpoint;
                }
                field("Attachment Limit Bytes"; Rec."Attachment Limit Bytes")
                {
                    ApplicationArea = All;
                    BlankZero = true;
                }
                field("Chat Path"; Rec."Chat Path")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the path of the chat endpoint. Leave it empty to use the standard endpoint of the provider; for Azure OpenAI, that is the chat completions endpoint of the deployment in Model. For a model on the Responses API, enter a path that ends in /responses, with its api-version query if it needs one.', Comment = 'is-IS=Tilgreinir slóð spjallendapunktsins. Skildu reitinn eftir auðan til að nota staðlaðan endapunkt veitandans; fyrir Azure OpenAI er það chat completions-endapunktur uppsetningarinnar í reitnum Líkan. Fyrir líkan á Responses API skaltu slá inn slóð sem endar á /responses, ásamt api-version fyrirspurn ef líkanið þarf hana.';
                    Enabled = ChatPathVisible;
                }
                field("Models Path"; Rec."Models Path")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the path that lists the models. It is only used for the lookup in Model. When it is empty for Azure OpenAI, the lookup has no list and you type the deployment name.', Comment = 'is-IS=Tilgreinir slóðina sem telur upp líkönin. Hún er aðeins notuð fyrir uppflettinguna í reitnum Líkan. Þegar hún er auð fyrir Azure OpenAI hefur uppflettingin engan lista og þú slærð inn heiti uppsetningarinnar.';
                    Enabled = ModelsPathVisible;
                }
                field(Model; Rec.Model)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the model to use. For Azure OpenAI, enter the name of the deployment. Leave it empty only if the provider has a default model: Anthropic, xAI or Google Gemini.', Comment = 'is-IS=Tilgreinir líkanið sem á að nota. Fyrir Azure OpenAI skaltu slá inn heiti uppsetningarinnar. Skildu reitinn aðeins eftir auðan ef veitandinn er með sjálfgefið líkan: Anthropic, xAI eða Google Gemini.';
                    Enabled = HasExternalEndpoint;
                    ShowMandatory = ModelRequired;

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
                        TempArgument: Record "Bifrost Chat Argument ori" temporary;
                        TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
                        Provider: Interface "Bifrost LangModel Provider ori";
                        NoLookupMsg: Label 'This provider does not support model lookup. Type the model name manually.', Comment = 'is-IS=Þessi veitandi styður ekki uppflettingu á líkönum. Sláðu inn heiti líkansins handvirkt.';
                        NoModelsPathMsg: Label 'No list of models is available because Models Path is empty. Type the name of the deployment in Model.', Comment = 'is-IS=Enginn listi yfir líkön er tiltækur því að reiturinn Líkanaslóð er auður. Sláðu inn heiti uppsetningarinnar í reitinn Líkan.';
                    begin
                        Provider := Rec."Chat Provider";
                        if not GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::SupportsModelSelection) then begin
                            Message(NoLookupMsg);
                            exit(false);
                        end;
                        if (Rec."Chat Provider" = Rec."Chat Provider"::"Azure OpenAI") and (Rec."Models Path" = '') then begin
                            Message(NoModelsPathMsg);
                            exit(false);
                        end;
                        TestCtx.SetLanguageModel(Rec.Code);
                        BuildPageArgument(TempArgument);
                        ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::GetAvailableModels);
                        TempArgument.GetModels(TempNameValueBuffer);
                        if not TempArgument."Result Boolean" then begin
                            TestCtx.ClearLanguageModel();
                            exit(false);
                        end;
                        TestCtx.ClearLanguageModel();
                        TempNameValueBuffer.Name := Rec.Model;
                        CurrPage.SaveRecord();
                        Commit(); // Persist pending card edits so the Name/Value Lookup Page.RunModal is not blocked by an open write transaction.
                        if Page.RunModal(Page::"Name/Value Lookup", TempNameValueBuffer) = Action::LookupOK then begin
                            Text := TempNameValueBuffer.Name;
                            exit(true);
                        end;
                        exit(false);
                    end;
                }
            }
            group(Authentication)
            {
                Caption = 'Authentication', Comment = 'is-IS=Auðkenning';
                Visible = RequiresApiKeyVisible;
                InstructionalText = 'API keys are kept in the Bifrost secret store, not on this record. Use the API Key actions to enter or remove a key.', Comment = 'is-IS=API-lyklar eru geymdir í leyndarmálageymslu Bifröst, ekki á þessari færslu. Notaðu aðgerðirnar fyrir API-lykla til að setja inn eða fjarlægja lykil.';

                field(HasPersonalKeyField; HasPersonalKey)
                {
                    ApplicationArea = All;
                    Caption = 'Personal Key Stored', Comment = 'is-IS=Persónulegur lykill geymdur';
                    ToolTip = 'Indicates whether you have a personal API key stored. A personal key takes priority over the shared key.', Comment = 'is-IS=Gefur til kynna hvort þú sért með persónulegan API-lykil geymdan. Persónulegur lykill hefur forgang yfir sameiginlegan lykil.';
                    Editable = false;
                }
                field(HasServiceKeyField; HasServiceKey)
                {
                    ApplicationArea = All;
                    Caption = 'Shared Key Stored', Comment = 'is-IS=Sameiginlegur lykill geymdur';
                    ToolTip = 'Indicates whether a shared API key is stored for the whole company.', Comment = 'is-IS=Gefur til kynna hvort sameiginlegur API-lykill sé geymdur fyrir allt fyrirtækið.';
                    Editable = false;
                    Enabled = HasServiceKeyPerm;
                }
                group(KeyMissingHintGroup)
                {
                    ShowCaption = false;
                    Visible = KeyMissingVisible;

                    field(KeyMissingHintField; KeyMissingHint)
                    {
                        ApplicationArea = All;
                        Caption = 'Note', Comment = 'is-IS=Athugasemd';
                        ToolTip = 'Specifies what to do when no API key is stored for this language model yet.', Comment = 'is-IS=Tilgreinir hvað eigi að gera þegar enginn API-lykill er geymdur fyrir þetta mállíkan.';
                        Editable = false;
                        MultiLine = true;
                        ShowCaption = false;
                        Style = Unfavorable;
                    }
                }
            }
            group(SkillContent)
            {
                Caption = 'Skill', Comment = 'is-IS=Hæfni';
                InstructionalText = 'The markdown skill instructions injected into the chat when this language model is active.', Comment = 'is-IS=Hæfnileiðbeiningar á markdown-sniði sem eru settar inn í spjallið þegar þetta mállíkan er virkt.';
            }
            usercontrol(SkillEditor; "Text Editor ori")
            {
                ApplicationArea = All;

                trigger ControlReady()
                begin
                    SkillEditorReady := true;
                    CurrPage.SkillEditor.SetPlaceholder(SkillPlaceholderTxt);
                    CurrPage.SkillEditor.SetReadOnly(not CurrPage.Editable());
                    CurrPage.SkillEditor.SetContent(Rec.GetSkill());
                end;

                trigger ContentChanged(Content: Text)
                begin
                    if not CurrPage.Editable() then
                        exit;

                    Rec.SetSkill(Content);
                    Rec.Modify(true);
                end;
            }
            group(UsagePricing)
            {
                Caption = 'Usage and pricing', Comment = 'is-IS=Notkun og verð';
                field("Input Price per 1M"; Rec."Input Price per 1M") { ApplicationArea = All; }
                field("Output Price per 1M"; Rec."Output Price per 1M") { ApplicationArea = All; }
                field("Usage Currency Code"; Rec."Usage Currency Code") { ApplicationArea = All; }
                field(MonthInputTokens; MonthInputTokens)
                {
                    Caption = 'Input tokens this month', Comment = 'is-IS=Inntakstákn þessa mánaðar';
                    ApplicationArea = All;
                    Editable = false;
                    ToolTip = 'Shows input tokens in detail and daily totals for this model and the selected usage currency.', Comment = 'is-IS=Sýnir inntakstákn í nákvæmum færslum og dagsamtölum fyrir mállíkanið og valinn gjaldmiðil.';
                }
                field(MonthOutputTokens; MonthOutputTokens)
                {
                    Caption = 'Output tokens this month', Comment = 'is-IS=Úttakstákn þessa mánaðar';
                    ApplicationArea = All;
                    Editable = false;
                    ToolTip = 'Shows output tokens in detail and daily totals for this model and the selected usage currency.', Comment = 'is-IS=Sýnir úttakstákn í nákvæmum færslum og dagsamtölum fyrir mállíkanið og valinn gjaldmiðil.';
                }
                field(MonthCost; MonthCost)
                {
                    Caption = 'Cost this month', Comment = 'is-IS=Kostnaður þessa mánaðar';
                    ApplicationArea = All;
                    Editable = false;
                    DecimalPlaces = 0 : 8;
                    ToolTip = 'Shows historical cost for this model in the selected usage currency, including compressed daily totals.', Comment = 'is-IS=Sýnir sögulegan kostnað mállíkans í völdum gjaldmiðli, ásamt þjöppuðum dagsamtölum.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(UsageLog)
            {
                Caption = 'Usage log', Comment = 'is-IS=Notkunarskrá';
                ApplicationArea = All;
                Image = Log;
                RunObject = page "LLM Usage Log ori";
                RunPageLink = "Language Model Code" = field(Code);
                ToolTip = 'Opens the content-free call history for this language model.', Comment = 'is-IS=Opnar kallsögu mállíkans án innihalds skilaboða.';
            }

            action(ImportDefaults)
            {
                ApplicationArea = All;
                Caption = 'Import Defaults', Comment = 'is-IS=Flytja inn sjálfgildi';
                ToolTip = 'Downloads the default skill content from the provider and populates this language model.', Comment = 'is-IS=Sækir sjálfgefið hæfniefni frá veitanda og fyllir þetta mállíkan.';
                Image = Import;
                Enabled = HasDefaultSkillUrl;

                trigger OnAction()
                var
                    ImportSuccessMsg: Label 'Default skill content imported successfully.', Comment = 'is-IS=Sjálfgefið hæfniefni flutt inn.';
                begin
                    if not Rec.ImportDefaultSkillResult() then
                        exit;
                    SkillTextValue := Rec.GetSkill();
                    CurrPage.SkillEditor.SetContent(SkillTextValue);
                    Message(ImportSuccessMsg);
                end;
            }
            action(TestConnection)
            {
                ApplicationArea = All;
                Caption = 'Test Connection', Comment = 'is-IS=Prófa tengingu';
                ToolTip = 'Verifies that the selected provider is available and operational.', Comment = 'is-IS=Staðfestir að valinn veitandi sé tiltækur og starfhæfur.';
                Image = ValidateEmailLoggingSetup;

                trigger OnAction()
                var
                    TempArgument: Record "Bifrost Chat Argument ori" temporary;
                    TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
                    Provider: Interface "Bifrost LangModel Provider ori";
                    SuccessMsg: Label 'Connection test passed.', Comment = 'is-IS=Tengipróf tókst.';
                    TestFailedErr: Label 'Connection test failed. %1', Comment = '%1 = the provider error detail, is-IS=Tengipróf mistókst. %1';
                    Succeeded: Boolean;
                    ErrorDetail: Text;
                begin
                    Provider := Rec."Chat Provider";
                    TestCtx.SetLanguageModel(Rec.Code);
                    BuildPageArgument(TempArgument);
                    ExecuteProvider(Provider, TempArgument, TempArgument."Procedure Type"::TestConnection);
                    Succeeded := TempArgument."Result Boolean";
                    ErrorDetail := TempArgument.GetErrorMessage();
                    // Clear the session-wide test context before reporting, so a failed test does not
                    // leave every later chat in this session pinned to the language model just tested.
                    TestCtx.ClearLanguageModel();
                    if not Succeeded then
                        Error(TestFailedErr, ErrorDetail);
                    Message(SuccessMsg);
                end;
            }
            action(GetApiKey)
            {
                ApplicationArea = All;
                Caption = 'Get API Key', Comment = 'is-IS=Sækja API-lykil';
                ToolTip = 'Opens the provider documentation page where you can obtain an API key.', Comment = 'is-IS=Opnar skjalsíðu veitanda þar sem hægt er að sækja API-lykil.';
                Image = LinkWeb;
                Enabled = HasApiKeyDocsUrl;

                trigger OnAction()
                var
                    TempArgument: Record "Bifrost Chat Argument ori" temporary;
                    Provider: Interface "Bifrost LangModel Provider ori";
                begin
                    Provider := Rec."Chat Provider";
                    Hyperlink(GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyDocsUrl));
                end;
            }
            action(SetPersonalApiKey)
            {
                ApplicationArea = All;
                Caption = 'Set Personal API Key', Comment = 'is-IS=Setja inn persónulegan API-lykil';
                ToolTip = 'Enter your personal API key for this language model. It is stored in the Bifrost secret store for you only and takes priority over the shared key.', Comment = 'is-IS=Sláðu inn persónulegan API-lykil fyrir þetta mállíkan. Hann er geymdur í leyndarmálageymslu Bifröst fyrir þig eingöngu og hefur forgang yfir sameiginlega lykilinn.';
                Image = EncryptionKeys;
                Visible = RequiresApiKeyVisible;

                trigger OnAction()
                var
                    LangModelSecrets: Codeunit "LangModel Secrets ori";
                begin
                    CurrPage.SaveRecord();
                    if LangModelSecrets.SetUserKeyFromDialog(Rec.Code) then
                        UpdateAuthFlags();
                end;
            }
            action(ClearPersonalApiKey)
            {
                ApplicationArea = All;
                Caption = 'Clear Personal API Key', Comment = 'is-IS=Hreinsa persónulegan API-lykil';
                ToolTip = 'Remove your personal API key for this language model. Chat requests then fall back to the shared key.', Comment = 'is-IS=Fjarlægja persónulegan API-lykil fyrir þetta mállíkan. Spjallbeiðnir nota þá sameiginlega lykilinn.';
                Image = ClearLog;
                Visible = RequiresApiKeyVisible;
                Enabled = HasPersonalKey;

                trigger OnAction()
                var
                    LangModelSecrets: Codeunit "LangModel Secrets ori";
                begin
                    if not Confirm(ClearPersonalKeyQst, false, Rec.Code) then
                        exit;
                    LangModelSecrets.ClearUserKey(Rec.Code);
                    UpdateAuthFlags();
                end;
            }
            action(SetServiceApiKey)
            {
                ApplicationArea = All;
                Caption = 'Set Shared API Key', Comment = 'is-IS=Setja inn sameiginlegan API-lykil';
                ToolTip = 'Enter the shared API key used by every user without a personal key. Requires the BIFROST ChatSvc ori permission set.', Comment = 'is-IS=Sláðu inn sameiginlega API-lykilinn sem allir notendur án persónulegs lykils nota. Krefst heimildasamstæðunnar BIFROST ChatSvc ori.';
                Image = EncryptionKeys;
                Visible = RequiresApiKeyVisible;
                Enabled = HasServiceKeyPerm;

                trigger OnAction()
                var
                    LangModelSecrets: Codeunit "LangModel Secrets ori";
                begin
                    CurrPage.SaveRecord();
                    if LangModelSecrets.SetServiceKeyFromDialog(Rec.Code) then
                        UpdateAuthFlags();
                end;
            }
            action(ClearServiceApiKey)
            {
                ApplicationArea = All;
                Caption = 'Clear Shared API Key', Comment = 'is-IS=Hreinsa sameiginlegan API-lykil';
                ToolTip = 'Remove the shared API key of this language model. Requires the BIFROST ChatSvc ori permission set.', Comment = 'is-IS=Fjarlægja sameiginlega API-lykil þessa mállíkans. Krefst heimildasamstæðunnar BIFROST ChatSvc ori.';
                Image = ClearLog;
                Visible = RequiresApiKeyVisible;
                Enabled = HasServiceKeyPerm and HasServiceKey;

                trigger OnAction()
                var
                    LangModelSecrets: Codeunit "LangModel Secrets ori";
                begin
                    if not Confirm(ClearServiceKeyQst, false, Rec.Code) then
                        exit;
                    LangModelSecrets.ClearServiceKey(Rec.Code);
                    UpdateAuthFlags();
                end;
            }
            action(TryIt)
            {
                ApplicationArea = All;
                Caption = 'Try It', Comment = 'is-IS=Prófa';
                ToolTip = 'Opens a chat session using this language model so you can test it.', Comment = 'is-IS=Opnar spjall með þessu mállíkani svo þú getir prófað það.';
                Image = Action;

                trigger OnAction()
                var
                    TestCtx: Codeunit "Bifrost LangModel Test Ctx ori";
                begin
                    CurrPage.SaveRecord();
                    Commit();
                    TestCtx.SetLanguageModel(Rec.Code);
                    Page.RunModal(Page::"Chat Focus ori");
                    TestCtx.ClearLanguageModel();
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process', Comment = 'is-IS=Vinnsla';

                actionref(ImportDefaults_Promoted; ImportDefaults) { }
                actionref(TestConnection_Promoted; TestConnection) { }
                actionref(TryIt_Promoted; TryIt) { }
                actionref(GetApiKey_Promoted; GetApiKey) { }
            }
            group(Category_Keys)
            {
                Caption = 'API Keys', Comment = 'is-IS=API-lyklar';

                actionref(SetPersonalApiKey_Promoted; SetPersonalApiKey) { }
                actionref(ClearPersonalApiKey_Promoted; ClearPersonalApiKey) { }
                actionref(SetServiceApiKey_Promoted; SetServiceApiKey) { }
                actionref(ClearServiceApiKey_Promoted; ClearServiceApiKey) { }
            }
        }
    }

    var
        MonthInputTokens: BigInteger;
        MonthOutputTokens: BigInteger;
        MonthCost: Decimal;
        SkillTextValue: Text;
        KeyMissingHint: Text;
        SkillPlaceholderTxt: Label 'Enter skill instructions in markdown...', Comment = 'is-IS=Sláðu inn hæfnileiðbeiningar á markdown-sniði...';
        KeyMissingHintTxt: Label 'No API key is stored for this language model yet. Keys cannot be moved from another extension - use Set Personal API Key or Set Shared API Key to enter it once.', Comment = 'is-IS=Enginn API-lykill er geymdur fyrir þetta mállíkan. Ekki er hægt að flytja lykla frá annarri viðbót - notaðu Setja inn persónulegan API-lykil eða Setja inn sameiginlegan API-lykil til að slá hann inn einu sinni.';
        ClearPersonalKeyQst: Label 'Remove your personal API key for language model %1?', Comment = '%1 = language model code, is-IS=Fjarlægja persónulega API-lykilinn þinn fyrir mállíkanið %1?';
        ClearServiceKeyQst: Label 'Remove the shared API key for language model %1? Every user without a personal key loses access.', Comment = '%1 = language model code, is-IS=Fjarlægja sameiginlega API-lykilinn fyrir mállíkanið %1? Allir notendur án persónulegs lykils missa aðgang.';
        HasExternalEndpoint: Boolean;
        ChatPathVisible: Boolean;
        ModelsPathVisible: Boolean;
        BaseUrlRequired: Boolean;
        ModelRequired: Boolean;
        HasApiKeyDocsUrl: Boolean;
        HasDefaultSkillUrl: Boolean;
        RequiresApiKeyVisible: Boolean;
        HasPersonalKey: Boolean;
        HasServiceKey: Boolean;
        HasServiceKeyPerm: Boolean;
        KeyMissingVisible: Boolean;
        SkillEditorReady: Boolean;

    trigger OnAfterGetCurrRecord()
    var
        UsageEntries: Record "LLM Usage Log ori";
        Compression: Codeunit "LLM Usage Compression ori";
    begin
        if UsageEntries.ReadPermission() then
            Compression.MonthTotals(Rec.Code, Rec."Usage Currency Code", MonthInputTokens, MonthOutputTokens, MonthCost);
        SkillTextValue := Rec.GetSkill();
        if SkillEditorReady then begin
            CurrPage.SkillEditor.SetReadOnly(not CurrPage.Editable());
            CurrPage.SkillEditor.SetContent(SkillTextValue);
        end;
        UpdateProviderFlags();
        UpdateAuthFlags();
    end;

    local procedure UpdateProviderFlags()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        Provider := Rec."Chat Provider";
        HasExternalEndpoint := GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::HasExternalEndpoint);
        ChatPathVisible := GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::RequiresChatPath);
        ModelsPathVisible := GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::RequiresModelsPath);
        BaseUrlRequired := HasExternalEndpoint and (GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetDefaultBaseUrl) = '');
        ModelRequired := HasExternalEndpoint and (GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetDefaultModel) = '');
        HasApiKeyDocsUrl := GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetApiKeyDocsUrl) <> '';
        HasDefaultSkillUrl := (GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetDefaultSkillUrl) <> '') or (GetProviderText(Provider, TempArgument, TempArgument."Procedure Type"::GetDefaultSkillText) <> '');
        RequiresApiKeyVisible := GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::RequiresApiKey);
    end;

    local procedure UpdateAuthFlags()
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        Provider: Interface "Bifrost LangModel Provider ori";
    begin
        Provider := Rec."Chat Provider";
        if not GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::RequiresApiKey) then begin
            HasPersonalKey := false;
            HasServiceKey := false;
            HasServiceKeyPerm := false;
            KeyMissingVisible := false;
            KeyMissingHint := '';
            exit;
        end;
        HasServiceKeyPerm := GetProviderBool(Provider, TempArgument, TempArgument."Procedure Type"::HasServiceKeyPermission);
        HasServiceKey := LangModelSecrets.HasServiceKey(Rec.Code);
        HasPersonalKey := LangModelSecrets.HasUserKey(Rec.Code);
        KeyMissingVisible := not HasServiceKey and not HasPersonalKey;
        if KeyMissingVisible then
            KeyMissingHint := KeyMissingHintTxt
        else
            KeyMissingHint := '';
    end;

    [NonDebuggable]
    local procedure BuildPageArgument(var TempArgument: Record "Bifrost Chat Argument ori" temporary)
    var
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        ApiKeyValue: SecretText;
    begin
        TempArgument.Init();
        TempArgument."Language Model SystemId" := Rec.SystemId;
        TempArgument."Base URL" := Rec."Base URL";
        TempArgument.Model := Rec.Model;
        TempArgument."Timeout Ms" := Rec."Timeout Seconds" * 1000;
        TempArgument."Max Tokens" := Rec."Max Tokens";
        TempArgument."Context Tokens" := Rec.GetContextTokens();
        TempArgument."Chat Path" := Rec."Chat Path";
        TempArgument."Models Path" := Rec."Models Path";
        if LangModelSecrets.TryGetApiKey(Rec.Code, ApiKeyValue) then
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

}
