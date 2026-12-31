namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>The playbook events of Bifrost Language Models (#218).</summary>
enumextension 10035456 "LLM Bifrost Event Type ori" extends "Bifrost Event Type ori"
{
    value(10035456; "Budget Reached")
    {
        Caption = 'Budget Reached', Comment = 'is-IS=Mörkum notkunar náð';
        Implementation = "Bifrost Event ori" = "LLM Budget Reached Event ori",
                         "Bifrost Event Setup ori" = "LLM Budget Reached Event ori";
    }
}
