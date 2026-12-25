namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>Shows the language model code on the Bifrost Group card.</summary>
pageextension 10035453 "Bifrost Group Card LangMdl ori" extends "Bifrost Group Card ori"
{
    layout
    {
        addlast(General)
        {
            field("Bifrost Language Model Code"; Rec."Bifrost Language Model Code")
            {
                ApplicationArea = All;
                Caption = 'Language Model Code', Comment = 'is-IS=Kóði mállíkans';
                ToolTip = 'Specifies the language model that users in this group chat with in Bifrost Chat. A user''s own Language Model Code wins. A code on the default group gives chat to every user without their own code or group code.', Comment = 'is-IS=Tilgreinir mállíkanið sem notendur í þessum hópi spjalla við í Bifröst spjalli. Eigin kóði notandans gildir fremur. Kóði á sjálfgefna hópnum gefur öllum notendum án eigin kóða eða hópkóða aðgang að spjalli.';
            }
        }
    }
}
