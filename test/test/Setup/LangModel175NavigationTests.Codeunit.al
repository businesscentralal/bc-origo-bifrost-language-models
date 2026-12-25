namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Issues 175/204: Bifrost setup navigation and permission boundaries in both supported languages.
/// </summary>
codeunit 96088 "LangModel 175 Navigation Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";

    /// <summary>
    /// AC1/AC3: the English Related action is visible, enabled and opens the setup page.
    /// </summary>
    [Test]
    procedure AC01_AC03_EnglishActionOpensSetup()
    begin
        VerifyNavigation(1033, 'Bifrost Language Models Setup');
    end;

    /// <summary>
    /// AC1/AC2/AC3: the Icelandic Related action opens the same setup page.
    /// </summary>
    [Test]
    procedure AC01_AC02_AC03_IcelandicActionOpensSetup()
    begin
        VerifyNavigation(1039, 'Uppsetning Bifröst mállíkana');
    end;

    /// <summary>
    /// A navigation assertion failure restores the caller's session language.
    /// </summary>
    [Test]
    procedure FailedNavigationRestoresLanguage()
    var
        PreviousLanguage: Integer;
        NavigationLanguage: Integer;
    begin
        // [GIVEN] Navigation in a language different from the caller's session.
        PreviousLanguage := GlobalLanguage();
        if PreviousLanguage = 1039 then
            NavigationLanguage := 1033
        else
            NavigationLanguage := 1039;

        // [WHEN] The destination caption assertion fails.
        asserterror VerifyNavigation(NavigationLanguage, 'Unexpected setup caption');

        // [THEN] The original assertion is preserved and the session language is restored.
        Assert.ExpectedError('The setup page must open in the requested language.');
        Assert.AreEqual(PreviousLanguage, GlobalLanguage(), 'Failed navigation must restore the session language.');
    end;

    /// <summary>Issue 204 AC2: the app's Full set retains bilingual access to the same setup page.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_FullOpensSetupBothLanguages()
    begin
        // [GIVEN] The overview prerequisites and the app's own unchanged Full set.
        SetOverviewPrerequisites();
        LibraryLowerPermissions.AddPermissionSet('BIFROST LLM ori');
        // [WHEN/THEN] The original action still opens the same destination in either language.
        VerifyNavigation(1033, 'Bifrost Language Models Setup');
        VerifyNavigation(1039, 'Uppsetning Bifröst mállíkana');
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    /// <summary>Issue 204 AC2: the app's Read set retains bilingual access to the same setup page.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_ReadOpensSetupBothLanguages()
    begin
        // [GIVEN] The overview prerequisites and the app's own unchanged Read set.
        SetOverviewPrerequisites();
        LibraryLowerPermissions.AddPermissionSet('BIFROST LLM Rd ori');
        // [WHEN/THEN] The original action still opens the same destination in either language.
        VerifyNavigation(1033, 'Bifrost Language Models Setup');
        VerifyNavigation(1039, 'Uppsetning Bifröst mállíkana');
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    /// <summary>Issue 204 AC2: the prerequisites alone open the overview, but the setup page stays refused.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_RestrictedCannotOpenSetup()
    begin
        // [GIVEN] The same prerequisites as the Full and Read cases, without a Language Models set.
        SetOverviewPrerequisites();
        // [WHEN/THEN] The action is visible and enabled, and opening the setup page is refused in either language.
        VerifyRestrictedNavigation(1033);
        VerifyRestrictedNavigation(1039);
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    local procedure SetOverviewPrerequisites()
    begin
        // Foundation's API set opens the Bifrost page and is not extended by this app.
        // Foundation's Full and Read sets are, so they would hide what the app's own sets grant.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST API ori');
    end;

    local procedure VerifyRestrictedNavigation(LanguageId: Integer)
    var
        BifrostPage: TestPage "Bifrost ori";
        PreviousLanguage: Integer;
        NavigationSucceeded: Boolean;
        NavigationError: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        NavigationSucceeded := TryVerifyRestrictedNavigation(BifrostPage);
        if not NavigationSucceeded then
            NavigationError := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        if not NavigationSucceeded then
            Error(NavigationError);
    end;

    [TryFunction]
    local procedure TryVerifyRestrictedNavigation(var BifrostPage: TestPage "Bifrost ori")
    begin
        // [GIVEN] A user who can open the overview but lacks setup-page execution.
        BifrostPage.OpenView();
        // [THEN] The action keeps the measured state from before the promotion: visible and enabled.
        Assert.IsTrue(BifrostPage.LangModelSetup.Visible(), 'The setup action must stay visible.');
        Assert.IsTrue(BifrostPage.LangModelSetup.Enabled(), 'The setup action must stay enabled.');
        // [WHEN/THEN] Invoking it is refused when the setup page reads its settings (table 10035434).
        asserterror BifrostPage.LangModelSetup.Invoke();
        Assert.ExpectedErrorCode('TestWrapped:Permission');
        Assert.ExpectedError('TableData 10035434 LangModel Ask Setup ori');
        BifrostPage.Close();
    end;

    local procedure VerifyNavigation(LanguageId: Integer; ExpectedCaption: Text)
    var
        PreviousLanguage: Integer;
        NavigationSucceeded: Boolean;
        NavigationError: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        NavigationSucceeded := TryVerifyNavigation(ExpectedCaption);
        if not NavigationSucceeded then
            NavigationError := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        if not NavigationSucceeded then
            Error(NavigationError);
    end;

    [TryFunction]
    local procedure TryVerifyNavigation(ExpectedCaption: Text)
    var
        BifrostPage: TestPage "Bifrost ori";
        SetupPage: TestPage "LangModel Setup ori";
    begin
        // [ASSUMPTION] This navigation has no input; the destination may contain zero language models.
        // [GIVEN] The Bifrost page in the requested language, without requiring a selected record.
        BifrostPage.OpenView();
        Assert.IsTrue(BifrostPage.LangModelSetup.Visible(), 'Language Models setup must be visible.');
        Assert.IsTrue(BifrostPage.LangModelSetup.Enabled(), 'Language Models setup must be enabled.');

        // [WHEN] The user invokes the Related action.
        SetupPage.Trap();
        BifrostPage.LangModelSetup.Invoke();

        // [THEN] The setup page opens and exposes its model and tool counts.
        Assert.AreEqual(ExpectedCaption, SetupPage.Caption(), 'The setup page must open in the requested language.');
        Assert.IsTrue(SetupPage.LanguageModelCount.AsInteger() >= 0, 'The setup model count must be readable.');
        Assert.IsTrue(SetupPage.ToolCount.AsInteger() >= 0, 'The setup tool count must be readable.');
        SetupPage.Close();
        BifrostPage.Close();
    end;
}
