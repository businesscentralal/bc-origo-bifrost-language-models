namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;
using System.Apps;
using System.Environment.Configuration;

/// <summary>Reports the caller's minimum Language Models setup to Help.Apps.Get without changing setup or contacting a provider.</summary>
codeunit 10035449 "LangModel App Status ori"
{
    Access = Internal;
    InherentPermissions = X;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Help Apps Events ori", OnGetAppStatus, '', false, false)]
    local procedure OnGetAppStatus(AppId: Guid; Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        Model: Record "Bifrost Language Model ori";
        AppInfo: ModuleInfo;
        ModelReady: Boolean;
        AccessReady: Boolean;
        HttpReady: Boolean;
        ModelStepTxt: Label 'Choose a language model and provider', Comment = 'is-IS=Veldu mállíkan og veitanda';
        ModelActionTxt: Label 'Open Language Models, configure a provider and endpoint, and choose a default model or assign one to your user.', Comment = 'is-IS=Opnaðu Mállíkön, stilltu veitanda og endapunkt og veldu sjálfgefið líkan eða úthlutaðu þér líkani.';
        AccessStepTxt: Label 'Configure provider access', Comment = 'is-IS=Stilltu aðgang að veitanda';
        AccessActionTxt: Label 'Enter a shared or personal API key for the selected model in Bifrost App Secrets. For Copilot, activate the Bifrost capability on Copilot & agent capabilities.', Comment = 'is-IS=Skráðu sameiginlegan eða persónulegan API-lykil valda líkansins í leyndarmálum forrita Bifröst. Fyrir Copilot skaltu virkja Bifröst á síðunni Copilot & agent capabilities.';
        HttpStepTxt: Label 'Allow provider HTTP requests', Comment = 'is-IS=Leyfðu HTTP-beiðnir til veitanda';
        HttpActionTxt: Label 'Allow HTTP requests for Bifrost Language Models in Extension Management, Configure. Copilot does not need this setting.', Comment = 'is-IS=Leyfðu HTTP-beiðnir fyrir Bifröst mállíkön í viðbótastjórnun, Stilla. Copilot þarf ekki þessa stillingu.';
        ReadyTxt: Label 'Read the available message types before sending a prompt.', Comment = 'is-IS=Lestu tiltækar skilaboðategundir áður en þú sendir fyrirmæli.';
        ScopeTxt: Label 'Status uses your model: your own, then your group''s, then the default group''s, then the default model.', Comment = 'is-IS=Staðan notar líkanið þitt: eigið líkan, síðan líkan hópsins þíns, síðan líkan sjálfgefna hópsins og loks sjálfgefna líkanið.';
        ScopeChatTxt: Label 'Chat needs a user, group or default group model (the global Default model is not used for chat) and chat permissions.', Comment = 'is-IS=Spjall þarf líkan á notanda, hópi eða sjálfgefnum hóp (sjálfgefna líkanið er ekki notað í spjalli) og spjallheimildir.';
        ScopeCopilotTxt: Label 'Copilot prompts need an interactive client session.', Comment = 'is-IS=Copilot-fyrirmæli þurfa gagnvirka biðlaralotu.';

    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppId <> AppInfo.Id() then
            exit;

        ReadStatus(Model, ModelReady, AccessReady, HttpReady);
        AppStatus.SetReady(ModelReady and AccessReady and HttpReady);
        if Detail then begin
            AppStatus.AddStep('MODEL', ModelStepTxt, ModelReady);
            AppStatus.SetStepAction('MODEL', '', Page::"LangModel Setup ori", ModelActionTxt);
            AppStatus.AddStep('ACCESS', AccessStepTxt, AccessReady);
            AppStatus.SetStepAction('ACCESS', '', Page::"LangModel Setup ori", AccessActionTxt);
            AppStatus.AddStep('HTTP', HttpStepTxt, HttpReady);
            AppStatus.SetStepAction('HTTP', '', Page::"LangModel Setup ori", HttpActionTxt);
            AppStatus.AddNote(ScopeTxt);
            AppStatus.AddNote(ScopeChatTxt);
            AppStatus.AddNote(ScopeCopilotTxt);
        end;
        if not ModelReady then
            AppStatus.SetNextStep(ModelActionTxt, '', Page::"LangModel Setup ori")
        else
            if not AccessReady then
                AppStatus.SetNextStep(AccessActionTxt, '', Page::"LangModel Setup ori")
            else
                if not HttpReady then
                    AppStatus.SetNextStep(HttpActionTxt, '', Page::"LangModel Setup ori")
                else
                    AppStatus.SetNextStep(ReadyTxt, 'Help.MessageTypes.Get', 0);
    end;

    local procedure ReadStatus(var Model: Record "Bifrost Language Model ori"; var ModelReady: Boolean; var AccessReady: Boolean; var HttpReady: Boolean)
    var
        AppSetting: Record "NAV App Setting";
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        Secrets: Codeunit "LangModel Secrets ori";
        Wizard: Codeunit "LangModel Wizard Mgt ori";
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
        ResolvedCode: Code[20];
        Provider: Interface "Bifrost LangModel Provider ori";
        AppInfo: ModuleInfo;
        ModelFound: Boolean;
        RequiresKey: Boolean;
        ExternalEndpoint: Boolean;
        Registered: Boolean;
        Active: Boolean;
        EndpointReady: Boolean;
    begin
        if not Model.ReadPermission() then
            exit;
        Model.ReadIsolation := IsolationLevel::ReadCommitted;
        Model.SetLoadFields(Code, "Chat Provider", "Base URL", Model);
        ResolvedCode := Resolver.ResolveForCurrentUser(Source);
        if ResolvedCode <> '' then
            ModelFound := Model.Get(ResolvedCode);
        if not ModelFound then begin
            Model.SetRange(Default, true);
            ModelFound := Model.FindFirst();
        end;
        if not ModelFound or (Model."Chat Provider" = Model."Chat Provider"::None) then
            exit;
        Provider := Model."Chat Provider";
        TempArgument."Procedure Type" := TempArgument."Procedure Type"::HasExternalEndpoint;
        Provider.Execute(TempArgument);
        ExternalEndpoint := TempArgument."Result Boolean";
        ModelReady := true;
        HttpReady := true;
        AccessReady := true;
        if ExternalEndpoint then begin
            TempArgument."Procedure Type" := TempArgument."Procedure Type"::GetDefaultBaseUrl;
            Provider.Execute(TempArgument);
            EndpointReady := (Model."Base URL" <> '') or (TempArgument.GetResultText() <> '');
            TempArgument."Procedure Type" := TempArgument."Procedure Type"::GetDefaultModel;
            Provider.Execute(TempArgument);
            ModelReady := EndpointReady and ((Model.Model <> '') or (TempArgument.GetResultText() <> ''));
            TempArgument."Procedure Type" := TempArgument."Procedure Type"::RequiresApiKey;
            Provider.Execute(TempArgument);
            RequiresKey := TempArgument."Result Boolean";
            if RequiresKey then
                AccessReady := Secrets.HasUserKey(Model.Code) or Secrets.HasServiceKey(Model.Code);
            NavApp.GetCurrentModuleInfo(AppInfo);
            AppSetting.SetLoadFields("Allow HttpClient Requests");
            HttpReady := false;
            if AppSetting.ReadPermission() then
                if AppSetting.Get(AppInfo.Id()) then
                    HttpReady := AppSetting."Allow HttpClient Requests";
        end else
            if Model."Chat Provider" = Model."Chat Provider"::Copilot then begin
                Wizard.GetCopilotStatus(Registered, Active);
                AccessReady := Registered and Active;
            end;
    end;
}
