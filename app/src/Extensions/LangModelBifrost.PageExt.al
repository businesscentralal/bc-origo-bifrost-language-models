namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>
/// Opens the setup and usage pages of Language Models from the Setup and History menus of the Bifrost page.
/// The usage pages are not in search, so each action is shown only to users who may open its page.
/// </summary>
pageextension 10035448 "LangModel Bifrost ori" extends "Bifrost ori"
{
    actions
    {
        addlast(Category_Setup)
        {
            actionref(LangModelSetup_Promoted; LangModelSetup)
            {
            }
            actionref(LLMUsageSetup_Promoted; LLMUsageSetup)
            {
            }
        }
        addlast(Category_Messages)
        {
            actionref(LLMUsageLog_Promoted; LLMUsageLog)
            {
            }
            actionref(LLMUsageDaily_Promoted; LLMUsageDaily)
            {
            }
        }
        addafter(BifrostSetup)
        {
            action(LangModelSetup)
            {
                ApplicationArea = All;
                Caption = 'Bifrost Language Models Setup', Comment = 'is-IS=Uppsetning Bifröst mállíkana';
                ToolTip = 'Open the setup page of Bifrost Language Models, with the models, the MCP tool server and the provider API keys.', Comment = 'is-IS=Opna uppsetningarsíðu Bifröst mállíkana, með líkönunum, MCP-verkfæraþjóni og API-lyklum veitenda.';
                Image = Setup;
                RunObject = page "LangModel Setup ori";
            }
            action(LLMUsageSetup)
            {
                ApplicationArea = All;
                Caption = 'LLM Usage Setup', Comment = 'is-IS=Uppsetning mállíkananotkunar';
                ToolTip = 'Choose whether language model calls are recorded, and after how many days they can be compressed into daily totals.', Comment = 'is-IS=Veldu hvort köll í mállíkön eru skráð og eftir hve marga daga má þjappa þeim í dagsamtöl.';
                Image = Setup;
                RunObject = page "LLM Usage Setup ori";
                AccessByPermission = page "LLM Usage Setup ori" = X;
                Visible = UsageSetupAllowed;
            }
        }
        addafter(BifrostDeleteLog)
        {
            action(LLMUsageLog)
            {
                ApplicationArea = All;
                Caption = 'LLM Usage Log', Comment = 'is-IS=Notkunarskrá mállíkana';
                ToolTip = 'View the recorded language model calls, with user, model, tokens and estimated cost.', Comment = 'is-IS=Skoða skráð köll í mállíkön, með notanda, mállíkani, táknum og áætluðum kostnaði.';
                Image = Log;
                RunObject = page "LLM Usage Log ori";
                AccessByPermission = page "LLM Usage Log ori" = X;
            }
            action(LLMUsageDaily)
            {
                ApplicationArea = All;
                Caption = 'LLM Daily Usage', Comment = 'is-IS=Dagleg mállíkananotkun';
                ToolTip = 'View the daily totals of compressed language model calls, by model and currency.', Comment = 'is-IS=Skoða dagsamtöl þjappaðra kalla í mállíkön, eftir mállíkani og gjaldmiðli.';
                Image = Statistics;
                RunObject = page "LLM Usage Daily ori";
                AccessByPermission = page "LLM Usage Daily ori" = X;
            }
        }
    }

    trigger OnOpenPage()
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        // AccessByPermission on the page does not hide the action from a user without the right, so the right to read the settings decides.
        UsageSetupAllowed := UsageSetup.ReadPermission();
    end;

    var
        UsageSetupAllowed: Boolean;
}
