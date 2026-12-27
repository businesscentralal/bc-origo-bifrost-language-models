namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;
using System.Globalization;

/// <summary>
/// The one resolver for the Language Model Code of a user: the user's own code, then the code on the
/// assigned group, then the code on the default group. It never reads the Default flag on the language model.
/// Nothing is cached, so a change takes effect on the next call.
/// It also resolves the Bifrost language of the current user (#221).
/// </summary>
codeunit 10035452 "LangModel Resolver ori"
{
    Access = Internal;
    InherentPermissions = X;
    // The groups are read through Foundation's resolver; the code on the group is read here, so a
    // normal user needs no new right to read group setup. Setup and Language are read for the language only.
    Permissions = tabledata "User Setup ori" = R, tabledata "Bifrost Group ori" = R, tabledata "Setup ori" = R, tabledata Language = R;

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

    /// <summary>
    /// #221: the Bifrost language of the current user, in Foundation's order: the user's own code, the assigned group,
    /// the default group, Bifrost Setup. A code without a Windows language falls through to the next level.
    /// </summary>
    /// <returns>Windows language id, or 0 when no Bifrost language is set; the caller then keeps the session language.</returns>
    internal procedure ResolveLanguageId() LanguageId: Integer
    var
        UserSetup: Record "User Setup ori";
        GroupResolver: Codeunit "Group Resolver ori";
        EffectiveGroup: Code[20];
        DefaultGroup: Code[20];
    begin
        UserSetup.SetLoadFields("Language Code");
        if UserSetup.Get(UserSecurityId()) then
            LanguageId := WindowsLanguageId(UserSetup."Language Code");
        if LanguageId <> 0 then
            exit;

        EffectiveGroup := GroupResolver.GetEffectiveGroupCode(UserSecurityId());
        LanguageId := GroupLanguageId(EffectiveGroup);
        if LanguageId <> 0 then
            exit;

        DefaultGroup := GroupResolver.GetDefaultGroupCode();
        if DefaultGroup <> EffectiveGroup then
            LanguageId := GroupLanguageId(DefaultGroup);
        if LanguageId = 0 then
            LanguageId := SetupLanguageId();
    end;

    local procedure GroupLanguageId(GroupCode: Code[20]): Integer
    var
        BifrostGroup: Record "Bifrost Group ori";
    begin
        if GroupCode = '' then
            exit(0);
        BifrostGroup.SetLoadFields("Language Code");
        if BifrostGroup.Get(GroupCode) then
            exit(WindowsLanguageId(BifrostGroup."Language Code"));
    end;

    local procedure SetupLanguageId(): Integer
    var
        SetupRef: RecordRef;
        LanguageCode: Code[10];
    begin
        // Foundation has no public procedure for this language, and the field is internal to Foundation: read it by number.
        SetupRef.Open(Database::"Setup ori");
        if not SetupRef.ReadPermission() then
            exit(0);
        if not SetupRef.FieldExist(DefaultLanguageCodeFieldNo()) then
            exit(0);
        SetupRef.SetLoadFields(DefaultLanguageCodeFieldNo());
        if not SetupRef.FindFirst() then
            exit(0);
        LanguageCode := SetupRef.Field(DefaultLanguageCodeFieldNo()).Value();
        exit(WindowsLanguageId(LanguageCode));
    end;

    local procedure DefaultLanguageCodeFieldNo(): Integer
    begin
        exit(14); // "Setup ori"."Default Language Code"
    end;

    local procedure WindowsLanguageId(LanguageCode: Code[10]): Integer
    var
        Language: Record Language;
    begin
        if (LanguageCode = '') or not Language.ReadPermission() then
            exit(0);
        Language.SetLoadFields("Windows Language ID");
        if Language.Get(LanguageCode) then
            exit(Language."Windows Language ID");
    end;
}
