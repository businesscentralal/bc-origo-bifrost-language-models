namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue 230: the usage pages open from the Bifrost page, and only for users who may open them.
/// Issue 233: usage actions belong to History; setup actions stay in Setup.
/// </summary>
codeunit 96186 "LangModel 230 Usage Nav Tests"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ShownTok: Label 'log %1, daily %2, setup %3', Locked = true;

    // Issue 233 AC1: Page Action does not expose page-extension promoted references on BC 29.
    // Per the accepted clarification, menu placement is verified from the AL diff and bilingual Web Client captures.
    // The permission and page-opening tests below remain the runtime proof for AC2.

    /// <summary>AC2: the usage admin set opens all three pages, in English and Icelandic.</summary>
    [Test]
    procedure AC2_UsageAdminOpensAllPages()
    begin
        // [GIVEN] A user who can open the Bifrost page and has the usage admin set.
        SetUser('BIFROST LLM Use ori');
        // [WHEN/THEN] Each action opens its own page.
        VerifyInBothLanguages(true, true);
    end;

    /// <summary>AC2: the full Language Models set includes the usage admin set and opens all three pages.</summary>
    [Test]
    procedure AC2_FullSetOpensAllPages()
    begin
        // [GIVEN] A user with the app's full set.
        SetUser('BIFROST LLM ori');
        // [WHEN/THEN] Each action opens its own page.
        VerifyInBothLanguages(true, true);
    end;

    /// <summary>AC2: the usage read set opens the log and the daily usage, and does not show the setup action.</summary>
    [Test]
    procedure AC2_UsageReadOpensLogAndDailyOnly()
    begin
        // [GIVEN] A user who can open the Bifrost page and has the usage read set.
        SetUser('BIFROST LLM UseR ori');
        // [WHEN/THEN] Two actions open their page, the setup action is not there.
        VerifyInBothLanguages(true, false);
    end;

    /// <summary>AC2: the Language Models read set has no right to the usage pages, so no usage action is shown.</summary>
    [Test]
    procedure AC2_LanguageModelsReadSeesNoUsageAction()
    begin
        // [GIVEN] A user with the app's read set, which does not contain the usage pages.
        SetUser('BIFROST LLM Rd ori');
        // [WHEN/THEN] None of the three actions is there.
        VerifyInBothLanguages(false, false);
    end;

    /// <summary>AC2: a user without a Language Models set sees none of the three actions.</summary>
    [Test]
    procedure AC2_UserWithoutRightSeesNoUsageAction()
    begin
        // [GIVEN] A user who can only open the Bifrost page.
        SetUser('');
        // [WHEN/THEN] None of the three actions is there.
        VerifyInBothLanguages(false, false);
    end;

    local procedure SetUser(PermissionSetId: Code[20])
    begin
        // Foundation's API set opens the Bifrost page and is not extended by this app.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST API ori');
        if PermissionSetId <> '' then
            LibraryLowerPermissions.AddPermissionSet(PermissionSetId);
    end;

    local procedure VerifyInBothLanguages(UsageExpected: Boolean; SetupExpected: Boolean)
    begin
        VerifyInLanguage(1033, UsageExpected, SetupExpected);
        VerifyInLanguage(1039, UsageExpected, SetupExpected);
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    local procedure VerifyInLanguage(LanguageId: Integer; UsageExpected: Boolean; SetupExpected: Boolean)
    var
        PreviousLanguage: Integer;
        Succeeded: Boolean;
        ErrorText: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Succeeded := TryVerifyActions(LanguageId, UsageExpected, SetupExpected);
        if not Succeeded then
            ErrorText := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        if not Succeeded then
            Error(ErrorText);
    end;

    [TryFunction]
    local procedure TryVerifyActions(LanguageId: Integer; UsageExpected: Boolean; SetupExpected: Boolean)
    var
        BifrostPage: TestPage "Bifrost ori";
        UsageLog: TestPage "LLM Usage Log ori";
        UsageDaily: TestPage "LLM Usage Daily ori";
        UsageSetup: TestPage "LLM Usage Setup ori";
    begin
        BifrostPage.OpenView();
        Assert.IsTrue(BifrostPage.LangModelSetup.Visible(), 'The page must be open and show the existing setup action.');
        Assert.AreEqual(
            StrSubstNo(ShownTok, UsageExpected, UsageExpected, SetupExpected),
            StrSubstNo(ShownTok, IsLogShown(BifrostPage), IsDailyShown(BifrostPage), IsSetupShown(BifrostPage)),
            'The usage actions shown on the Bifrost page.');

        if UsageExpected then begin
            UsageLog.Trap();
            BifrostPage.LLMUsageLog.Invoke();
            Assert.AreEqual(ExpectedText(LanguageId, 'LLM Usage Log', 'Notkunarskrá mállíkana'), UsageLog.Caption(), 'The usage log must open in the requested language.');
            UsageLog.Close();

            UsageDaily.Trap();
            BifrostPage.LLMUsageDaily.Invoke();
            Assert.AreEqual(ExpectedText(LanguageId, 'LLM Daily Usage', 'Dagleg mállíkananotkun'), UsageDaily.Caption(), 'The daily usage must open in the requested language.');
            UsageDaily.Close();
        end;

        if SetupExpected then begin
            UsageSetup.Trap();
            BifrostPage.LLMUsageSetup.Invoke();
            Assert.IsTrue(UsageSetup.Caption().StartsWith(ExpectedText(LanguageId, 'LLM Usage Setup', 'Uppsetning mállíkananotkunar')), 'The usage setup must open in the requested language.');
            UsageSetup.Close();
        end;
        BifrostPage.Close();
    end;

    local procedure IsLogShown(var BifrostPage: TestPage "Bifrost ori") Shown: Boolean
    begin
        // An action the platform removed for this user raises an error on the test page instead of answering false.
        if not TryGetLogVisible(BifrostPage, Shown) then
            Shown := false;
    end;

    [TryFunction]
    local procedure TryGetLogVisible(var BifrostPage: TestPage "Bifrost ori"; var Shown: Boolean)
    begin
        Shown := BifrostPage.LLMUsageLog.Visible();
    end;

    local procedure IsDailyShown(var BifrostPage: TestPage "Bifrost ori") Shown: Boolean
    begin
        // An action the platform removed for this user raises an error on the test page instead of answering false.
        if not TryGetDailyVisible(BifrostPage, Shown) then
            Shown := false;
    end;

    [TryFunction]
    local procedure TryGetDailyVisible(var BifrostPage: TestPage "Bifrost ori"; var Shown: Boolean)
    begin
        Shown := BifrostPage.LLMUsageDaily.Visible();
    end;

    local procedure IsSetupShown(var BifrostPage: TestPage "Bifrost ori") Shown: Boolean
    begin
        // An action the platform removed for this user raises an error on the test page instead of answering false.
        if not TryGetSetupVisible(BifrostPage, Shown) then
            Shown := false;
    end;

    [TryFunction]
    local procedure TryGetSetupVisible(var BifrostPage: TestPage "Bifrost ori"; var Shown: Boolean)
    begin
        Shown := BifrostPage.LLMUsageSetup.Visible();
    end;

    local procedure ExpectedText(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;
}
