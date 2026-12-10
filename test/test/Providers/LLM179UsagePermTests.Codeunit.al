namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.TestLibraries.Utilities;

/// <summary>Issue 179: recording usage needs no LLM permission set, licence or table permission on the caller.</summary>
codeunit 96174 "LLM 179 Usage Perm Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";

    /// <summary>AC1: a user with no table permissions gets the usage row with tokens, prices and a request log row.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC01_MinimalUser_RowWritten()
    var
        Model: Record "Bifrost Language Model ori";
        UsageLog: Record "LLM Usage Log ori";
        BeforeCount: Integer;
        ExpectedTokens: BigInteger;
        ExpectedOutput: BigInteger;
    begin
        // Story #179 AC1 | Risk: usage bookkeeping fails for a user without LLM permissions.
        PrepareModel(Model);
        LibraryLowerPermissions.SetOutsideO365Scope();
        BeforeCount := UsageLog.Count();
        RecordCall(Model, true, 200);
        Assert.AreEqual(BeforeCount + 1, UsageLog.Count(), 'One usage row written.');
        UsageLog.FindLast();
        ExpectedTokens := 100;
        ExpectedOutput := 25;
        Assert.AreEqual(ExpectedTokens, UsageLog."Input Tokens", 'Input tokens.');
        Assert.AreEqual(ExpectedOutput, UsageLog."Output Tokens", 'Output tokens.');
        Assert.AreEqual(Model."Input Price per 1M", UsageLog."Input Price per 1M", 'Input price from the model.');
        Assert.AreEqual(Model."Output Price per 1M", UsageLog."Output Price per 1M", 'Output price from the model.');
        Assert.AreEqual(Model.Code, UsageLog."Language Model Code", 'Model code from the model.');
        Assert.IsTrue(UsageLog.Success, 'Success.');
        VerifyRequestLog(UsageLog);
    end;

    /// <summary>AC2: the same user cannot read or modify the usage log directly.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC02_MinimalUser_NoDirectAccess()
    var
        UsageLog: Record "LLM Usage Log ori";
    begin
        // Story #179 AC2 | Risk: inherent permissions leak to the caller.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('LLM179 MinUser ori');
        Assert.IsFalse(UsageLog.ReadPermission(), 'No read on the usage log.');
        Assert.IsFalse(UsageLog.WritePermission(), 'No write on the usage log.');
        asserterror UsageLog.FindFirst();
        Assert.AreNotEqual('', GetLastErrorText(), 'A permission error is raised.');
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    /// <summary>AC3: a failed provider call is recorded too, without a permission error.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC03_MinimalUser_FailedCall_RowWritten()
    var
        Model: Record "Bifrost Language Model ori";
        UsageLog: Record "LLM Usage Log ori";
        BeforeCount: Integer;
    begin
        // Story #179 AC3 | Risk: a permission error masks the provider error.
        PrepareModel(Model);
        LibraryLowerPermissions.SetOutsideO365Scope();
        BeforeCount := UsageLog.Count();
        RecordCall(Model, false, 503);
        Assert.AreEqual(BeforeCount + 1, UsageLog.Count(), 'One usage row written.');
        UsageLog.FindLast();
        Assert.IsFalse(UsageLog.Success, 'Failure recorded.');
        Assert.AreEqual('HTTP_503', UsageLog."Error Code", 'Provider status kept.');
        Assert.AreEqual(Model.Code, UsageLog."Language Model Code", 'Model code from the model.');
        VerifyRequestLog(UsageLog);
    end;

    local procedure PrepareModel(var Model: Record "Bifrost Language Model ori")
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        LibraryLowerPermissions.SetOutsideO365Scope();
        // #197: usage recording is off by default; these scenarios are about a recording user.
        UsageSetup.EnsureDefault();
        UsageSetup."Record Usage" := true;
        UsageSetup.Modify();
        Model.Init();
        Model.Code := CopyStr('X179-' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Model."Chat Provider" := Enum::"Bifrost LangModel Prov. ori"::"Custom LLM";
        Model.Model := 'x-usage-model';
        Model."Base URL" := 'https://example.invalid';
        Model."Input Price per 1M" := 2;
        Model."Output Price per 1M" := 8;
        Model."Usage Currency Code" := 'USD';
        Model.Insert();
        Commit();
    end;

    local procedure RecordCall(Model: Record "Bifrost Language Model ori"; Success: Boolean; HttpStatus: Integer)
    var
        TempArgument: Record "Bifrost Chat Argument ori" temporary;
        TempEntry: Record "LLM Usage Log ori" temporary;
        Usage: Codeunit "LLM Usage Recorder ori";
        Response: JsonObject;
    begin
        TempArgument."Language Model SystemId" := Model.SystemId;
        TempArgument.Model := Model.Model;
        TempArgument."Invocation Source" := 'Chat';
        if Success then
            Response.ReadFrom('{"usage":{"prompt_tokens":100,"completion_tokens":25}}');
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet('LLM179 MinUser ori');
        Usage.SetContext(TempArgument);
        Usage.BeginScope();
        Usage.BeginCall(TempEntry);
        Usage.FinishCall(TempEntry, Response, Success, HttpStatus);
        Usage.EndScope();
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;

    local procedure VerifyRequestLog(UsageLog: Record "LLM Usage Log ori")
    var
        RequestLog: Record "Request Log ori";
    begin
        Assert.IsTrue(UsageLog."Request Log Entry No." > 0, 'Correlated request log entry number.');
        Assert.IsTrue(RequestLog.Get(UsageLog."Request Log Entry No."), 'Request log row exists.');
    end;
}
