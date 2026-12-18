namespace Origo.Bifrost.LanguageModels.Test;
using Microsoft.Purchases.Document;
using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;

using System.TestLibraries.Utilities;

/// <summary>
/// Tests for #209: the Chat via Bifrost action sits on the Purchase Order List and Purchase Return Order List
/// (not on the lines pages) and follows the Bifrost Chat visibility.
/// </summary>
codeunit 96179 "LLM 209 Purch List Chat Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    procedure PurchaseOrderList_ChatConfigured_ActionVisible()
    var
        PurchaseOrderList: TestPage "Purchase Order List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [SCENARIO] AC1/AC4: page 9307 shows Chat via Bifrost when chat is configured for the user.
        OriginalProvider := ConfigureChat(true);
        PurchaseOrderList.OpenView();
        Assert.IsTrue(PurchaseOrderList.ori_BifrostChat.Visible(), 'Chat via Bifrost should be visible on Purchase Order List.');
        PurchaseOrderList.Close();
        Restore(OriginalProvider);
    end;

    [Test]
    procedure PurchaseOrderList_ChatNotConfigured_ActionHidden()
    var
        PurchaseOrderList: TestPage "Purchase Order List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [SCENARIO] AC4: the action is hidden when chat is off for the user.
        OriginalProvider := ConfigureChat(false);
        PurchaseOrderList.OpenView();
        Assert.IsFalse(PurchaseOrderList.ori_BifrostChat.Visible(), 'Chat via Bifrost should be hidden when chat is not configured.');
        PurchaseOrderList.Close();
        Restore(OriginalProvider);
    end;

    [Test]
    procedure PurchaseReturnOrderList_ChatConfigured_ActionVisible()
    var
        PurchReturnOrderList: TestPage "Purchase Return Order List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [SCENARIO] AC2: page 9311 shows Chat via Bifrost when chat is configured for the user.
        OriginalProvider := ConfigureChat(true);
        PurchReturnOrderList.OpenView();
        Assert.IsTrue(PurchReturnOrderList.ori_BifrostChat.Visible(), 'Chat via Bifrost should be visible on Purchase Return Order List.');
        PurchReturnOrderList.Close();
        Restore(OriginalProvider);
    end;

    [Test]
    procedure PurchaseReturnOrderList_ChatNotConfigured_ActionHidden()
    var
        PurchReturnOrderList: TestPage "Purchase Return Order List";
        OriginalProvider: Enum "Chat Provider Type ori";
    begin
        // [SCENARIO] AC4: the action is hidden on page 9311 when chat is off.
        OriginalProvider := ConfigureChat(false);
        PurchReturnOrderList.OpenView();
        Assert.IsFalse(PurchReturnOrderList.ori_BifrostChat.Visible(), 'Chat via Bifrost should be hidden when chat is not configured.');
        PurchReturnOrderList.Close();
        Restore(OriginalProvider);
    end;

    local procedure ConfigureChat(Configured: Boolean) OriginalProvider: Enum "Chat Provider Type ori"
    var
        BifrostSetup: Record "Setup ori";
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        BifrostUserSetup: Record "User Setup ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        if not BifrostSetup.Get() then begin
            BifrostSetup.Init();
            BifrostSetup.Insert(true);
        end;
        OriginalProvider := BifrostSetup."Chat Provider Type";
        BifrostSetup."Chat Provider Type" := Enum::"Chat Provider Type ori"::LanguageModels;
        BifrostSetup.Modify(false);

        BifrostLanguageModel.DeleteAll(true);
        BifrostLanguageModel.Init();
        BifrostLanguageModel.Code := 'LLM209';
        BifrostLanguageModel."Chat Provider" := Enum::"Bifrost LangModel Prov. ori"::Mock;
        BifrostLanguageModel.Insert(true);

        if not BifrostUserSetup.Get(UserSecurityId()) then begin
            BifrostUserSetup.Init();
            BifrostUserSetup."User Security ID" := UserSecurityId();
            BifrostUserSetup.Insert(true);
        end;
        BifrostUserSetup."Bifrost Language Model Code" := 'LLM209';
        BifrostUserSetup.Modify(true);

        MockProvider.Reset();
        MockProvider.SetIsConfigured(Configured);
    end;

    local procedure Restore(OriginalProvider: Enum "Chat Provider Type ori")
    var
        BifrostSetup: Record "Setup ori";
        BifrostLanguageModel: Record "Bifrost Language Model ori";
        BifrostUserSetup: Record "User Setup ori";
        MockProvider: Codeunit "Mock Bifrost Chat Provider";
    begin
        MockProvider.Reset();
        BifrostLanguageModel.DeleteAll(true);
        if BifrostUserSetup.Get(UserSecurityId()) then
            BifrostUserSetup.Delete(true);
        if BifrostSetup.Get() then begin
            BifrostSetup."Chat Provider Type" := OriginalProvider;
            BifrostSetup.Modify(false);
        end;
    end;
}
