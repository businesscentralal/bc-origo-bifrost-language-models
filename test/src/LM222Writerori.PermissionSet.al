namespace Origo.Bifrost.LanguageModels.Test;

using Microsoft.Foundation.AuditCodes;
using Origo.Bifrost;

/// <summary>
/// #222: an API user who may change Reason Code and has no permission set of the Language Models app.
/// BIFROST API ori grants execute on all codeunits, which hides a missing execute right on the field guard, so that
/// one codeunit is excluded. The user can then run the guard only through the codeunit's own inherent right.
/// </summary>
permissionset 96182 "LM222 Writer ori"
{
    Access = Internal;
    Assignable = true;
    Caption = 'LM222 Writer', Locked = true;
    IncludedPermissionSets = "BIFROST API ori";
    ExcludedPermissionSets = "LM222 No Guard ori";
    Permissions = tabledata "Reason Code" = RM;
}
