namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue 175: the Bifrost Related action opens Language Models setup in either supported language.
/// </summary>
codeunit 96088 "LangModel 175 Navigation Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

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
