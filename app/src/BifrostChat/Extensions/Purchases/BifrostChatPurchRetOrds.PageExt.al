namespace Origo.Bifrost.LanguageModels;
using Microsoft.Purchases.Document;

using Origo.Bifrost.LanguageModels;
using Origo.Bifrost;

/// <summary>
/// Obsolete: retained for compatibility. Adds the Bifrost Chat action to Purchase Return Orders.
/// </summary>
pageextension 10035369 "Bifrost Chat PurchRetOrds ori" extends "Purchase Return Orders"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'This extension targets the wrong page (a lines page, not the document list). Use the "Purchase Return Order List" extension instead.';
    ObsoleteTag = '28.0.8.0';
    ContextSensitiveHelpPage = 'bifrost-chat';
    actions
    {
        addlast(Processing)
        {
            action(ori_BifrostChat)
            {
                Caption = 'Chat via Bifrost', Comment = 'is-IS=Spjalla með Bifröst';
                ToolTip = 'Chat about this return order in Business Central.', Comment = 'is-IS=Spjalla um þessa vöruskilapöntun í Business Central.';
                ApplicationArea = All;
                Visible = false;
                Image = SparkleFilled;

                trigger OnAction()
                var
                    ChatProvider: Codeunit "LangModel Chat Provider ori";
                begin
                    ChatProvider.OpenRecordChat(Database::"Purchase Header", Rec.SystemId, StrSubstNo('%1 %2', Rec."Document Type", Rec."No."));
                end;
            }
        }
        addlast(Category_Process)
        {
            actionref(ori_BifrostChat_Promoted; ori_BifrostChat)
            {
            }
        }
    }

    var
        ChatBoxVisible: Boolean;

    trigger OnOpenPage()
    var
        BifrostChatMgt: Codeunit "Bifrost Chat Mgt ori";
    begin
        ChatBoxVisible := BifrostChatMgt.ShowBifrostChat();
    end;

}
