namespace Origo.Bifrost.LanguageModels;

/// <summary>The limit of one Budget Reached event line. Opens from the event line only.</summary>
page 10035456 "LLM Budget Setup ori"
{
    PageType = Card;
    SourceTable = "LLM Budget Setting ori";
    Caption = 'LLM Budget Limit', Comment = 'is-IS=Mörk mállíkananotkunar';
    ApplicationArea = All;
    UsageCategory = None;
    Extensible = false;
    InsertAllowed = false;
    DeleteAllowed = false;
    ContextSensitiveHelpPage = 'bifrost-lang-model-card';

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'Monthly Limit', Comment = 'is-IS=Mánaðarmörk';
                field("Limit Type"; Rec."Limit Type")
                {
                    ApplicationArea = All;

                    trigger OnValidate()
                    begin
                        RefreshMissing();
                    end;
                }
                field("Limit"; Rec."Limit")
                {
                    ApplicationArea = All;

                    trigger OnValidate()
                    begin
                        RefreshMissing();
                    end;
                }
                field(MissingValueText; MissingValue)
                {
                    ApplicationArea = All;
                    Visible = IsMissing;
                    Editable = false;
                    MultiLine = true;
                    ShowCaption = false;
                    Style = Attention;
                    ToolTip = 'Specifies which value is missing. The event does not run until it is filled in.', Comment = 'is-IS=Tilgreinir hvaða gildi vantar. Atburðurinn keyrir ekki fyrr en það hefur verið fyllt út.';
                }
                field(RecordingOffText; RecordingOffLbl)
                {
                    ApplicationArea = All;
                    Visible = not IsRecording;
                    Editable = false;
                    MultiLine = true;
                    ShowCaption = false;
                    Style = Attention;
                    ToolTip = 'Specifies that the event is not reported while usage recording is off.', Comment = 'is-IS=Tilgreinir að atburðurinn sé ekki tilkynntur meðan slökkt er á notkunarskráningu.';
                }
                field(OpenUsageSetup; OpenUsageSetupLbl)
                {
                    ApplicationArea = All;
                    Visible = not IsRecording;
                    Editable = false;
                    ShowCaption = false;
                    ToolTip = 'Opens LLM Usage Setup, where Record LLM Usage is turned on.', Comment = 'is-IS=Opnar uppsetningu mállíkananotkunar þar sem kveikt er á skráningu notkunar mállíkana.';

                    trigger OnDrillDown()
                    begin
                        Page.RunModal(Page::"LLM Usage Setup ori");
                        RefreshRecording();
                    end;
                }
            }
            group(Notice)
            {
                Caption = 'Good to Know', Comment = 'is-IS=Gott að vita';
                field(NoticeText; NoticeLbl)
                {
                    ApplicationArea = All;
                    Editable = false;
                    MultiLine = true;
                    ShowCaption = false;
                    ToolTip = 'Specifies what the limit does.', Comment = 'is-IS=Tilgreinir hvað mörkin gera.';
                }
                field(PriceNoticeText; PriceLbl)
                {
                    ApplicationArea = All;
                    Editable = false;
                    MultiLine = true;
                    ShowCaption = false;
                    ToolTip = 'Specifies where the estimated cost comes from.', Comment = 'is-IS=Tilgreinir hvaðan áætlaði kostnaðurinn kemur.';
                }
            }
        }
    }

    var
        IsRecording: Boolean;
        IsMissing: Boolean;
        MissingValue: Text;
        NoticeLbl: Label 'This is a notice, not a block: calls to the language model continue. The event is reported once when a model passes the limit in a calendar month. The filter on the event line picks the models.', Comment = 'is-IS=Þetta er tilkynning, ekki lokun: kall í mállíkanið heldur áfram. Atburðurinn er tilkynntur einu sinni þegar líkan fer yfir mörkin í almanaksmánuði. Afmörkun atburðarlínunnar velur líkönin.';
        PriceLbl: Label 'Cost is an estimate from the prices on the Language Model card. A model without prices has no cost, so a cost limit never fires for it.', Comment = 'is-IS=Kostnaður er áætlun út frá verði á spjaldi mállíkansins. Líkan án verðs hefur engan kostnað og því næst kostnaðarmark aldrei fyrir það.';
        RecordingOffLbl: Label 'Record LLM Usage is off. The event is not reported until it is turned on.', Comment = 'is-IS=Slökkt er á skráningu notkunar mállíkana. Atburðurinn er ekki tilkynntur fyrr en kveikt er á henni.';
        OpenUsageSetupLbl: Label 'Open LLM Usage Setup', Comment = 'is-IS=Opna uppsetningu mállíkananotkunar';

    trigger OnOpenPage()
    begin
        RefreshRecording();
        EnsureLine();
        RefreshMissing();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        RefreshMissing();
    end;

    /// <summary>A new event line has no setting yet: an empty one, which never matches, is created for the card.</summary>
    local procedure EnsureLine()
    begin
        Rec.FilterGroup(2);
        if (Rec.GetFilter("Setup Code") <> '') and Rec.IsEmpty() and Rec.WritePermission() then begin
            Rec.Init();
            Rec."Setup Code" := Rec.GetRangeMin("Setup Code");
            Rec.Insert(true);
        end;
        Rec.FilterGroup(0);
    end;

    local procedure RefreshMissing()
    begin
        MissingValue := Rec.MissingText();
        IsMissing := MissingValue <> '';
    end;

    local procedure RefreshRecording()
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        IsRecording := UsageSetup.IsRecordingEnabled();
    end;
}
