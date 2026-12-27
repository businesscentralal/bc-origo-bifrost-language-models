namespace Origo.Bifrost.LanguageModels.Test;

using Microsoft.Foundation.AuditCodes;
using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;
using System.Environment;
using System.Reflection;
using System.TestLibraries.Utilities;

/// <summary>
/// #222: Foundation raises the field guard events in the session of the calling user. A user without any permission set of
/// this app must be able to change an unrelated table with Data.Records.Set, and the endpoint fields of the language models
/// must still be refused for that user.
/// </summary>
codeunit 96182 "LangModel 222 Guard Rights"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        EndpointHintTxt: Label 'Use the Bifrost Language Model card or the Bifrost Language Models setup page to change the endpoint fields.', Locked = true;
        EndpointUrlTok: Label 'https://example.invalid/lm222', Locked = true;
        FieldClosedTok: Label 'Field %1 must stay write restricted.', Comment = '%1 = field number', Locked = true;
        MissingPropertyTok: Label '%1 %2: InherentPermissions "%3", InherentEntitlements "%4"', Comment = '%1 = codeunit ID, %2 = codeunit name, %3 = inherent permissions, %4 = inherent entitlements', Locked = true;
        WriterRoleTok: Label 'LM222 Writer ori', Locked = true;

    /// <summary>A user without this app's permission sets changes an unrelated table in English.</summary>
    [Test]
    procedure DataRecordsSet_UnrelatedTable_NoAppPermissions_1033()
    begin
        AssertReasonCodeIsChanged(1033);
    end;

    /// <summary>A user without this app's permission sets changes an unrelated table in Icelandic.</summary>
    [Test]
    procedure DataRecordsSet_UnrelatedTable_NoAppPermissions_1039()
    begin
        AssertReasonCodeIsChanged(1039);
    end;

    /// <summary>Each endpoint field is refused by the guard, with and without force, in English.</summary>
    [Test]
    procedure DataRecordsSet_EndpointFields_NoAppPermissions_Refused_1033()
    begin
        AssertEndpointFieldsAreRefused(1033);
    end;

    /// <summary>Each endpoint field is refused by the guard, with and without force, in Icelandic.</summary>
    [Test]
    procedure DataRecordsSet_EndpointFields_NoAppPermissions_Refused_1039()
    begin
        AssertEndpointFieldsAreRefused(1039);
    end;

    /// <summary>The guard gives that user the same answer for each field as before; the neighbours stay open.</summary>
    [Test]
    procedure Guard_NoAppPermissions_SameFields()
    var
        LanguageModel: Record "Bifrost Language Model ori";
        ReasonCode: Record "Reason Code";
        WritePolicy: Codeunit "Write Policy ori";
        FieldNo: Integer;
    begin
        LowerToWriter();
        foreach FieldNo in EndpointFields() do
            Assert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Bifrost Language Model ori", FieldNo), StrSubstNo(FieldClosedTok, FieldNo));
        Assert.IsFalse(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Bifrost Language Model ori", LanguageModel.FieldNo(Model)), 'Model must stay open.');
        Assert.IsFalse(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Reason Code", ReasonCode.FieldNo(Description)), 'Reason Code must stay open.');
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>Execute is the only inherent right: the user still cannot read or write the language models.</summary>
    [Test]
    procedure InherentExecute_GivesNoDataAccess()
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        LowerToWriter();
        Assert.IsFalse(LanguageModel.ReadPermission(), 'The user must not read the language models.');
        Assert.IsFalse(LanguageModel.WritePermission(), 'The user must not write the language models.');
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>
    /// Fails when a codeunit of this app with an automatic subscriber on Message Argument ori lacks InherentPermissions = X or
    /// InherentEntitlements = X. A new guard codeunit is covered without a change here.
    /// </summary>
    [Test]
    procedure MessageArgumentSubscribers_HaveInherentExecute()
    var
        CodeUnitMetadata: Record "CodeUnit Metadata";
        EventSubscription: Record "Event Subscription";
        LanguageModelsApp: ModuleInfo;
        Checked: List of [Integer];
        Missing: TextBuilder;
    begin
        LowerPermissions.StopLoggingNAVPermissions();
        NavApp.GetModuleInfo('f1722684-0c24-4022-a2e0-0f63154aca76', LanguageModelsApp);
        EventSubscription.SetRange("Publisher Object Type", EventSubscription."Publisher Object Type"::Table);
        EventSubscription.SetRange("Publisher Object ID", Database::"Message Argument ori");
        EventSubscription.SetRange("Originating App Name", LanguageModelsApp.Name());
        EventSubscription.SetFilter("Subscriber Instance", '<>%1', 'Manual');
        if EventSubscription.FindSet() then
            repeat
                if not Checked.Contains(EventSubscription."Subscriber Codeunit ID") then begin
                    Checked.Add(EventSubscription."Subscriber Codeunit ID");
                    CodeUnitMetadata.Get(EventSubscription."Subscriber Codeunit ID");
                    if (CodeUnitMetadata.InherentPermissions <> 'X') or (CodeUnitMetadata.InherentEntitlements <> 'X') then
                        Missing.AppendLine(StrSubstNo(MissingPropertyTok, CodeUnitMetadata.ID, CodeUnitMetadata.Name, CodeUnitMetadata.InherentPermissions, CodeUnitMetadata.InherentEntitlements));
                end;
            until EventSubscription.Next() = 0;
        Assert.IsTrue(Checked.Contains(Codeunit::"LangModel Field Restrict ori"), 'The scan must find the known guard codeunit.');
        Assert.AreEqual('', Missing.ToText(), 'Codeunits with automatic subscribers on Message Argument ori need both properties set to X.');
    end;

    local procedure AssertReasonCodeIsChanged(LanguageId: Integer)
    var
        ReasonCode: Record "Reason Code";
        PreviousGuard: Integer;
        Response: JsonObject;
        ResponseText: Text;
    begin
        // [GIVEN] a reason code, an open change log write guard and a user without any permission set of this app
        LowerPermissions.StopLoggingNAVPermissions();
        PreviousGuard := SetChangeLogWriteGuard(0);
        ReasonCode.Init();
        ReasonCode.Code := NewCode();
        ReasonCode.Description := 'Before';
        ReasonCode.Insert();
        Commit(); // Data.Records.Set runs its write in a codeunit of its own and needs a closed transaction.
        LowerToWriter();

        // [WHEN] the user changes the description with the generic data type
        Response := Send(SetRequest(Database::"Reason Code", ReasonCode.Code, 'Description', 'After 222', false), LanguageId);
        LowerPermissions.StopLoggingNAVPermissions();

        // [THEN] the change is saved
        ReasonCode.Get(ReasonCode.Code);
        ReasonCode.Delete();
        SetChangeLogWriteGuard(PreviousGuard);
        Commit();
        Response.WriteTo(ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
        Assert.AreEqual('After 222', ReasonCode.Description, 'The new description must be saved.');
    end;

    local procedure AssertEndpointFieldsAreRefused(LanguageId: Integer)
    var
        LanguageModel: Record "Bifrost Language Model ori";
        FieldNo: Integer;
        ModelCode: Code[20];
    begin
        // [GIVEN] a language model and a user without any permission set of this app
        LowerPermissions.StopLoggingNAVPermissions();
        ModelCode := NewCode();
        LanguageModel.Init();
        LanguageModel.Code := ModelCode;
        LanguageModel."Chat Provider" := Enum::"Bifrost LangModel Prov. ori"::Mock;
        LanguageModel.Insert(true);
        Commit(); // The request is handled in a transaction of its own.

        // [WHEN] the user writes each endpoint field [THEN] the guard refuses it, also with force
        foreach FieldNo in EndpointFields() do begin
            AssertRefused(ModelCode, FieldNo, false, LanguageId);
            AssertRefused(ModelCode, FieldNo, true, LanguageId);
        end;

        // [THEN] the language model is unchanged
        LanguageModel.Get(ModelCode);
        LanguageModel.Delete(true);
        Commit();
        Assert.AreNotEqual(EndpointUrlTok, LanguageModel."Base URL", 'A refused write must not change Base URL.');
        Assert.AreNotEqual(EndpointUrlTok, LanguageModel."Chat Path", 'A refused write must not change Chat Path.');
        Assert.AreNotEqual(EndpointUrlTok, LanguageModel."Models Path", 'A refused write must not change Models Path.');
    end;

    local procedure AssertRefused(ModelCode: Code[20]; FieldNo: Integer; Force: Boolean; LanguageId: Integer)
    var
        RecRef: RecordRef;
        Response: JsonObject;
        ErrorText: Text;
        FieldName: Text;
        ResponseText: Text;
    begin
        RecRef.Open(Database::"Bifrost Language Model ori");
        FieldName := RecRef.Field(FieldNo).Name();
        RecRef.Close();
        LowerToWriter();
        Response := Send(SetRequest(Database::"Bifrost Language Model ori", ModelCode, FieldName, EndpointUrlTok, Force), LanguageId);
        LowerPermissions.StopLoggingNAVPermissions();
        Response.WriteTo(ResponseText);
        Assert.AreEqual('Error', Response.GetText('status'), ResponseText);
        // A missing right names the codeunit; the guard refusal names the field and the table.
        ErrorText := Response.GetText('error');
        Assert.IsTrue(ErrorText.Contains(Format(FieldNo, 0, 9)), 'The refusal must name the field: ' + ResponseText);
        Assert.IsTrue(ErrorText.Contains(Format(Database::"Bifrost Language Model ori", 0, 9)), 'The refusal must name the table: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains(Format(Codeunit::"LangModel Field Restrict ori", 0, 9)), 'The refusal must not come from a missing execute right: ' + ResponseText);
        Assert.AreEqual(LanguageId = 1033, Response.GetText('nextStep').Contains(EndpointHintTxt), 'The next step names the pages in the language of the request: ' + ResponseText);
    end;

    local procedure Send(Request: JsonObject; LanguageId: Integer) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
        RequestText: Text;
        ResponseText: Text;
        ResponseContentType: Text[100];
    begin
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Data.Records.Set", "Message Version ori"::"1.0", '', '', 'text/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsTrue(Response.ReadFrom(ResponseText), ResponseText);
    end;

    local procedure SetRequest(TableNo: Integer; KeyValue: Text; FieldName: Text; FieldValue: Text; Force: Boolean) Request: JsonObject
    var
        DataArray: JsonArray;
        Fields: JsonObject;
        PrimaryKey: JsonObject;
        RecordObject: JsonObject;
    begin
        PrimaryKey.Add('Code', KeyValue);
        Fields.Add(FieldName, FieldValue);
        RecordObject.Add('primaryKey', PrimaryKey);
        RecordObject.Add('fields', Fields);
        DataArray.Add(RecordObject);
        Request.Add('tableId', TableNo);
        Request.Add('data', DataArray);
        if Force then
            Request.Add('force', true);
    end;

    local procedure LowerToWriter()
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet(WriterRoleTok);
    end;

    /// <summary>Sets the change log write guard (Foundation keeps the field internal) and returns the value it had.</summary>
    local procedure SetChangeLogWriteGuard(NewValue: Integer) PreviousValue: Integer
    var
        BifrostSetup: Record "Setup ori";
        SetupRef: RecordRef;
        GuardField: FieldRef;
    begin
        if not BifrostSetup.Get() then
            BifrostSetup.Insert();
        SetupRef.GetTable(BifrostSetup);
        GuardField := SetupRef.Field(17);
        PreviousValue := GuardField.Value();
        GuardField.Value(NewValue);
        SetupRef.Modify();
    end;

    local procedure EndpointFields() Fields: List of [Integer]
    var
        LanguageModel: Record "Bifrost Language Model ori";
    begin
        Fields.Add(LanguageModel.FieldNo("Base URL"));
        Fields.Add(LanguageModel.FieldNo("Chat Path"));
        Fields.Add(LanguageModel.FieldNo("Models Path"));
    end;

    local procedure NewCode(): Code[10]
    begin
        exit(CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 10));
    end;
}
