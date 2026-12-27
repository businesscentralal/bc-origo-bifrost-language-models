namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>Test-only exclusion operand (#222): takes execute on the field guard away from a role with a codeunit wildcard.</summary>
permissionset 96183 "LM222 No Guard ori"
{
    Access = Internal;
    Assignable = false;
    Caption = 'LM222 No Guard', Locked = true;
    Permissions = codeunit "LangModel Field Restrict ori" = X;
}
