namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>A user who may run the event and read its settings, but has no usage or language model table data.</summary>
permissionset 96187 "LLM218 Reader ori"
{
    Access = Internal;
    Assignable = false;
    Caption = 'LLM218 Restricted Reader', Locked = true;
    IncludedPermissionSets = "LLM179 MinUser ori";
    Permissions = codeunit "LLM Budget Reached Event ori" = X,
                  codeunit "LLM Budget Monitor ori" = X,
                  table "LLM Budget Setting ori" = X,
                  tabledata "LLM Budget Setting ori" = R;
}
