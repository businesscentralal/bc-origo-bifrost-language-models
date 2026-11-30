namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>A user who may only run the usage recorder: no language model, usage log or request log table data.</summary>
permissionset 96173 "LLM179 MinUser ori"
{
    Access = Internal;
    Assignable = false;
    Caption = 'LLM179 Minimal User', Locked = true;
    Permissions = codeunit "LLM Usage Recorder ori" = X;
}
