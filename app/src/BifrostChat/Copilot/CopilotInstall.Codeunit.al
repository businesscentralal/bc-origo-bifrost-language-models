namespace Origo.Bifrost.LanguageModels;
using Origo.Bifrost;

using System.AI;
using System.Upgrade;

/// <summary>
/// Install codeunit of Bifrost Language Models.
/// Per database it registers the Copilot capability with Microsoft's Copilot framework; the same
/// registration runs again from "Copilot Upgrade ori".
/// Per company it registers the API key secrets of every existing language model with the Foundation secret store
/// and claims the chat provider through Foundation's "Setup ori".TryClaimChatProvider. It also inserts the
/// LLM.Prompt.Ask caps and defaults row (#120).
/// It never creates a language model: InitDefaultLanguageModel is called only on demand, from the
/// "Init Copilot Defaults" action on the Bifrost Language Model List page, so that installing the
/// app writes no setup data on its own.
/// </summary>
codeunit 10035390 "Copilot Install ori"
{
    Access = Internal;
    Subtype = Install;

    trigger OnInstallAppPerDatabase()
    begin
        RegisterCapability();
    end;

    trigger OnInstallAppPerCompany()
    begin
        RegisterSecrets();
        ClaimChatProvider();
        InitAskSetup();
        InitUsageSetupForInstall();
    end;

    /// <summary>
    /// Inserts the LLM.Prompt.Ask caps and defaults of the company (#120) with the values that were fixed before
    /// (caps 40 / 20 / 20000, defaults 15 / 10 / 8000), so nothing changes until an administrator raises them.
    /// An existing row is never changed. Called from install and from upgrade.
    /// </summary>
    /// <summary>Registers standard disabled retention policies and initializes compression defaults.</summary>
    procedure InitUsageSetup()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        Retention: Codeunit "LLM Usage Retention ori";
    begin
        Retention.InstallDefaults();
        if not UsageSetup.Get() then begin
            UsageSetup.Init();
            UsageSetup."Compress After Days" := 30;
            UsageSetup."Record Usage" := false;
            UsageSetup.Insert(true);
        end;
    end;

    /// <summary>Initializes a fresh company's usage setup and marks the legacy default migration complete.</summary>
    internal procedure InitUsageSetupForInstall()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UsageOffTagTok: Label 'ORI-LM-197-USAGE-RECORDING-OFF', Locked = true;
    begin
        InitUsageSetup();
        if not UpgradeTag.HasUpgradeTag(UsageOffTagTok) then
            UpgradeTag.SetUpgradeTag(UsageOffTagTok);
    end;

    /// <summary>Initializes the Ask configuration.</summary>
    procedure InitAskSetup()
    var
        AskSetup: Record "LangModel Ask Setup ori";
    begin
        AskSetup.InitSetup();
    end;

    /// <summary>
    /// Claims "Setup ori"."Chat Provider Type" for Language Models through Foundation's
    /// TryClaimChatProvider, which carries its own inherent permissions, so the caller needs no
    /// permission on "Setup ori" (OrigoSoftwareSolutions/bc-origo-bifrost-core#122, #251, #881).
    /// The claim succeeds only while the value is None or already LanguageModels; another app or an
    /// administrator that holds it is never overridden. Called from install and from upgrade.
    /// </summary>
    procedure ClaimChatProvider()
    var
        BifrostSetup: Record "Setup ori";
    begin
        // False means another provider already holds the claim; it is left unchanged, without telemetry or error.
        if BifrostSetup.TryClaimChatProvider(Enum::"Chat Provider Type ori"::LanguageModels) then
            exit;
    end;

    /// <summary>
    /// Registers the API key secrets of every existing language model with the Bifrost Foundation
    /// secret store, so the administrator sees on Bifrost App Secrets which keys still need a value.
    /// Idempotent - called from install and from upgrade.
    /// </summary>
    procedure RegisterSecrets()
    var
        LangModelSecrets: Codeunit "LangModel Secrets ori";
    begin
        LangModelSecrets.RegisterAll();
    end;

    /// <summary>
    /// Confirms the user's setup command, registers the capability before initializing the model,
    /// and reports success only after both operations complete. Cancellation leaves setup unchanged.
    /// </summary>
    /// <returns>True after successful initialization; false when the user declines.</returns>
    internal procedure InitCopilotDefaults(): Boolean
    var
        ConfirmQst: Label 'This will register the Bifrost Copilot capability as Microsoft Billed, create or update the COPILOT language model, and refresh its default skill content.\Do you want to continue?', Comment = 'is-IS=Þetta skráir Bifröst Copilot-getuna með reikningsgerðina Microsoft Billed, býr til eða uppfærir COPILOT-mállíkanið og uppfærir sjálfgefið hæfniefni.\Viltu halda áfram?';
        DoneMsg: Label 'Copilot defaults initialized successfully.', Comment = 'is-IS=Copilot-sjálfgildi frumstillt.';
    begin
        if not Confirm(ConfirmQst, false) then
            exit(false);
        RegisterCapability();
        InitDefaultLanguageModel();
        Message(DoneMsg);
        exit(true);
    end;

    /// <summary>
    /// Registers or updates the Bifrost Chat Copilot capability with Microsoft billing.
    /// </summary>
    procedure RegisterCapability()
    var
        CopilotCapability: Codeunit "Copilot Capability";
        LearnMoreUrlTok: Label 'https://docs.bifrost.origo.is/en-us/language-models/', Locked = true;
    begin
        if not CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Bifrost Chat ori") then
            CopilotCapability.RegisterCapability(
                Enum::"Copilot Capability"::"Bifrost Chat ori",
                Enum::"Copilot Availability"::"Generally Available",
                Enum::"Copilot Billing Type"::"Microsoft Billed",
                LearnMoreUrlTok)
        else
            CopilotCapability.ModifyCapability(
                Enum::"Copilot Capability"::"Bifrost Chat ori",
                Enum::"Copilot Availability"::"Generally Available",
                Enum::"Copilot Billing Type"::"Microsoft Billed",
                LearnMoreUrlTok);
    end;

    /// <summary>
    /// Creates the COPILOT language model when missing and refreshes its skill; preserves an existing default model.
    /// </summary>
    procedure InitDefaultLanguageModel()
    var
        LangModel: Record "Bifrost Language Model ori";
        DefaultSkill: Codeunit "Copilot Default Skill ori";
        CopilotCodeTok: Label 'COPILOT', Locked = true;
        CopilotDescTok: Label 'Bifrost Copilot', Comment = 'is-IS=Bifröst Copilot';
    begin
        if LangModel.Get(CopilotCodeTok) then begin
            // Update skill on existing role
            LangModel.SetSkill(DefaultSkill.GetSkillText());
#pragma warning disable AA0214
            LangModel.Modify(true);
#pragma warning restore AA0214
            exit;
        end;

        LangModel.Init();
        LangModel.Code := CopilotCodeTok;
        LangModel.Description := CopilotDescTok;
        LangModel."Chat Provider" := Enum::"Bifrost LangModel Prov. ori"::Copilot;
        LangModel.SetSkill(DefaultSkill.GetSkillText());

        LangModel.SetRange(Default, true);
        if LangModel.IsEmpty() then
            LangModel.Default := true;
        LangModel.SetRange(Default);

        LangModel.Insert(true);
    end;
}
