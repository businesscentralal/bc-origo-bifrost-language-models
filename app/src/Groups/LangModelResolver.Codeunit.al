namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>
/// The one resolver for the Language Model Code of a user: the user's own code, then the code on the
/// assigned group, then the code on the default group. It never reads the Default flag on the language model.
/// Nothing is cached, so a change takes effect on the next call.
/// </summary>
codeunit 10035452 "LangModel Resolver ori"
{
    Access = Internal;
    InherentPermissions = X;
    // The groups are read through Foundation's resolver; the code on the group is read here, so a
    // normal user needs no new right to read group setup.
    Permissions = tabledata "User Setup ori" = R, tabledata "Bifrost Group ori" = R;

    /// <summary>Resolves the code for the current user.</summary>
    internal procedure ResolveForCurrentUser(var Source: Enum "LangModel Code Source ori"): Code[20]
    begin
        exit(Resolve(UserSecurityId(), Source));
    end;

    /// <summary>
    /// Returns the effective code and where it comes from. A code naming a model that no longer exists is
    /// still returned; the caller reports it and does not fall through to the next level.
    /// </summary>
    internal procedure Resolve(ForUserSecurityId: Guid; var Source: Enum "LangModel Code Source ori"): Code[20]
    var
        UserSetup: Record "User Setup ori";
        BifrostGroup: Record "Bifrost Group ori";
        GroupResolver: Codeunit "Group Resolver ori";
        EffectiveGroup: Code[20];
        DefaultGroup: Code[20];
    begin
        Source := Source::None;

        UserSetup.SetLoadFields("Bifrost Language Model Code");
        if UserSetup.Get(ForUserSecurityId) then
            if UserSetup."Bifrost Language Model Code" <> '' then begin
                Source := Source::User;
                exit(UserSetup."Bifrost Language Model Code");
            end;

        BifrostGroup.SetLoadFields("Bifrost Language Model Code");
        EffectiveGroup := GroupResolver.GetEffectiveGroupCode(ForUserSecurityId);
        DefaultGroup := GroupResolver.GetDefaultGroupCode();
        if EffectiveGroup <> '' then
            if BifrostGroup.Get(EffectiveGroup) then
                if BifrostGroup."Bifrost Language Model Code" <> '' then begin
                    if EffectiveGroup = DefaultGroup then
                        Source := Source::Default
                    else
                        Source := Source::Group;
                    exit(BifrostGroup."Bifrost Language Model Code");
                end;

        if (DefaultGroup <> '') and (DefaultGroup <> EffectiveGroup) then
            if BifrostGroup.Get(DefaultGroup) then
                if BifrostGroup."Bifrost Language Model Code" <> '' then begin
                    Source := Source::Default;
                    exit(BifrostGroup."Bifrost Language Model Code");
                end;
    end;
}
