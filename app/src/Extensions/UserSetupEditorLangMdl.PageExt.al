namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>
/// Adds the language model assignment and the Bifrost Chat FactBox to the
/// Bifrost Foundation user setup editor.
/// </summary>
pageextension 10035402 "User Setup Editor LangMdl ori" extends "User Setup Editor ori"
{
    layout
    {
        addlast(General)
        {
            field("Bifrost Language Model Code"; Rec."Bifrost Language Model Code")
            {
                ApplicationArea = All;
                Caption = 'Language Model Code', Comment = 'is-IS=Kóði mállíkans';
                ToolTip = 'Specifies the language model this user chats with in Bifrost Chat. If empty, the language model of the user''s group or the default group is used. If none has one, Bifrost Chat is not available for this user.', Comment = 'is-IS=Tilgreinir mállíkanið sem þessi notandi spjallar við í Bifröst spjalli. Ef reiturinn er auður gildir mállíkan hóps notandans eða sjálfgefna hópsins. Ef ekkert þeirra hefur líkan er Bifröst spjall ekki tiltækt fyrir þennan notanda.';

                trigger OnValidate()
                begin
                    CurrPage.Update(true);
                end;
            }
            field(EffectiveLanguageModelCode; EffectiveCode)
            {
                ApplicationArea = All;
                Caption = 'Effective Language Model Code', Comment = 'is-IS=Gildandi kóði mállíkans';
                ToolTip = 'Shows the language model this user chats with: the user''s own code, otherwise the code on the user''s group, otherwise the code on the default group.', Comment = 'is-IS=Sýnir mállíkanið sem notandinn spjallar við: eigin kóða notandans, annars kóða á hópi notandans, annars kóða á sjálfgefna hópnum.';
                Editable = false;
            }
            field(EffectiveLanguageModelSource; EffectiveSource)
            {
                ApplicationArea = All;
                Caption = 'Language Model Code Source', Comment = 'is-IS=Uppruni kóða mállíkans';
                ToolTip = 'Shows where the effective language model code comes from: User, Group or Default.', Comment = 'is-IS=Sýnir hvaðan gildandi kóði mállíkans kemur: Notandi, Hópur eða Sjálfgefið.';
                Editable = false;
            }
        }
        addlast(FactBoxes)
        {
            part(ori_BifrostChatFactBox; "Bifrost Chat FactBox ori")
            {
                ApplicationArea = All;
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    var
        Resolver: Codeunit "LangModel Resolver ori";
        Source: Enum "LangModel Code Source ori";
    begin
        EffectiveCode := Resolver.Resolve(Rec."User Security ID", Source);
        if Source = Source::None then
            EffectiveSource := ''
        else
            EffectiveSource := Format(Source);
        CurrPage.ori_BifrostChatFactBox.Page.SetRecordContext(Database::"User Setup ori", Rec.SystemId, StrSubstNo(ChatContextCaptionLbl, Rec.TableCaption(), Rec."User Name"));
    end;

    var
        EffectiveCode: Code[20];
        EffectiveSource: Text;
        ChatContextCaptionLbl: Label '%1 %2', Locked = true;
}
