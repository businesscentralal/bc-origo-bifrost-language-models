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

    /// <summary>Issue 204 AC2: Full retains bilingual access to the same setup page.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_FullOpensSetupBothLanguages()
    begin
        // [GIVEN] The unchanged Full role, including its Language Models permission extension.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST Full ori');
        // [WHEN/THEN] The original action still opens the same destination in either language.
        VerifyNavigation(1033, 'Bifrost Language Models Setup');
        VerifyNavigation(1039, 'Uppsetning Bifröst mállíkana');
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    /// <summary>Issue 204 AC2: Read retains bilingual access to the same setup page.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_ReadOpensSetupBothLanguages()
    begin
        // [GIVEN] The unchanged Read role, including its Language Models permission extension.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST Read ori');
        // [WHEN/THEN] The original action still opens the same destination in either language.
        VerifyNavigation(1033, 'Bifrost Language Models Setup');
        VerifyNavigation(1039, 'Uppsetning Bifröst mállíkana');
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    /// <summary>Issue 204 AC2: a caller without setup execution retains the denied navigation boundary.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Issue204_AC02_RestrictedCannotOpenSetup()
    begin
        // [ASSUMPTION] The API role can open the inherent Bifrost overview but grants no LLM setup execution.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('BIFROST API ori');
        VerifyRestrictedNavigation(1033);
        VerifyRestrictedNavigation(1039);
        LibraryLowerPermissions.SetOutsideO365Scope();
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
        // [WHEN/THEN] Keep the platform's original disabled or hidden action, or its access-denied response.
        if BifrostPage.LangModelSetup.Visible() and BifrostPage.LangModelSetup.Enabled() then begin
            asserterror BifrostPage.LangModelSetup.Invoke();
            Assert.AreNotEqual('', GetLastErrorText(), 'Setup execution must remain denied.');
        end;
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
