namespace Origo.Bifrost.LanguageModels;
using Origo.Bifrost;

using System.Upgrade;

/// <summary>
/// Ensures the Copilot capability is registered after upgrade, that every language model
/// has its API key secrets registered with the Bifrost Foundation secret store, and that the chat
/// provider is claimed for Language Models when no other app holds it (#34, #35), and that the
/// LLM.Prompt.Ask caps and defaults row exists with the earlier fixed values (#120).
/// </summary>
codeunit 10035391 "Copilot Upgrade ori"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerDatabase()
    var
        Install: Codeunit "Copilot Install ori";
    begin
        Install.RegisterCapability();
    end;

    trigger OnUpgradePerCompany()
    var
        Install: Codeunit "Copilot Install ori";
    begin
        Install.RegisterSecrets();
        Install.ClaimChatProvider();
        Install.InitAskSetup();
        Install.InitUsageSetup();
        SetUsageRecordingOff();
    end;

    /// <summary>#197: the new Record Usage switch is false on every existing company, once.</summary>
    internal procedure SetUsageRecordingOff()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        UsageOffTagTok: Label 'ORI-LM-197-USAGE-RECORDING-OFF', Locked = true;
    begin
        if UpgradeTag.HasUpgradeTag(UsageOffTagTok) then
            exit;
        if UsageSetup.Get() then
            if UsageSetup."Record Usage" then begin
                UsageSetup."Record Usage" := false;
                UsageSetup.Modify(true);
            end;
        UpgradeTag.SetUpgradeTag(UsageOffTagTok);
    end;
}
