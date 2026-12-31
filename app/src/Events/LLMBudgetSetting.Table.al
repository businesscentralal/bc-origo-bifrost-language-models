namespace Origo.Bifrost.LanguageModels;

/// <summary>The limit of one Budget Reached event line. The page and the setup interface share these checks.</summary>
table 10035456 "LLM Budget Setting ori"
{
    Caption = 'LLM Budget Limit', Comment = 'is-IS=Mörk mállíkananotkunar';
    DataClassification = SystemMetadata;
    Extensible = false;
    InherentPermissions = r;
    InherentEntitlements = r;
    AllowInCustomizations = AsReadOnly;

    fields
    {
        field(1; "Setup Code"; Code[20])
        {
            Caption = 'Setup Code', Comment = 'is-IS=Uppsetningarkóti';
            ToolTip = 'Specifies the event line this limit belongs to.', Comment = 'is-IS=Tilgreinir atburðarlínuna sem mörkin tilheyra.';
        }
        field(2; "Limit Type"; Enum "LLM Budget Limit Type ori")
        {
            Caption = 'Limit Type', Comment = 'is-IS=Tegund marka';
            ToolTip = 'Specifies whether the limit counts estimated cost or tokens (input and output).', Comment = 'is-IS=Tilgreinir hvort mörkin telja áætlaðan kostnað eða tákn (inntak og úttak).';

            trigger OnValidate()
            var
                TypeErr: Label 'The limit type cannot be empty. Choose Cost or Tokens.', Comment = 'is-IS=Tegund marka má ekki vera auð. Veljið kostnað eða tákn.';
            begin
                if Rec."Limit Type" = Rec."Limit Type"::" " then
                    Error(TypeErr);
                CheckWholeTokens();
            end;
        }
        field(3; "Limit"; Decimal)
        {
            Caption = 'Limit', Comment = 'is-IS=Mörk';
            DecimalPlaces = 0 : 5;
            ToolTip = 'Specifies the monthly limit for each language model. Cost is in the usage currency of the model.', Comment = 'is-IS=Tilgreinir mánaðarleg mörk hvers mállíkans. Kostnaður er í notkunargjaldmiðli líkansins.';

            trigger OnValidate()
            var
                LimitErr: Label 'The limit must be above zero.', Comment = 'is-IS=Mörkin verða að vera hærri en núll.';
            begin
                if Rec."Limit" <= 0 then
                    Error(LimitErr);
                CheckWholeTokens();
            end;
        }
    }
    keys
    {
        key(PK; "Setup Code")
        {
            Clustered = true;
        }
    }

    /// <summary>True when both the limit type and the limit are set. An incomplete setting never matches.</summary>
    internal procedure IsComplete(): Boolean
    begin
        exit(("Limit Type" <> "Limit Type"::" ") and ("Limit" > 0));
    end;

    /// <summary>Says which value is missing and that the event does not run without it. Empty when the setting is complete.</summary>
    internal procedure MissingText(): Text
    var
        BothLbl: Label 'The limit type and the limit are missing. The event does not run until they are filled in.', Comment = 'is-IS=Tegund marka og mörkin vantar. Atburðurinn keyrir ekki fyrr en hvort tveggja hefur verið fyllt út.';
        TypeLbl: Label 'The limit type is missing. The event does not run until it is filled in.', Comment = 'is-IS=Tegund marka vantar. Atburðurinn keyrir ekki fyrr en hún hefur verið fyllt út.';
        LimitLbl: Label 'The limit is missing. The event does not run until it is filled in.', Comment = 'is-IS=Mörkin vantar. Atburðurinn keyrir ekki fyrr en þau hafa verið fyllt út.';
    begin
        if IsComplete() then
            exit('');
        if "Limit Type" <> "Limit Type"::" " then
            exit(LimitLbl);
        if "Limit" > 0 then
            exit(TypeLbl);
        exit(BothLbl);
    end;

    /// <summary>True when the month's total was below the limit before the save and is at or above it after.</summary>
    internal procedure IsPassed(CostBefore: Decimal; Cost: Decimal; TokensBefore: BigInteger; Tokens: BigInteger): Boolean
    begin
        if not IsComplete() then
            exit(false);
        if "Limit Type" = "Limit Type"::Cost then
            exit((CostBefore < "Limit") and (Cost >= "Limit"));
        exit((TokensBefore < "Limit") and (Tokens >= "Limit"));
    end;

    local procedure CheckWholeTokens()
    var
        WholeErr: Label 'A token limit must be a whole number.', Comment = 'is-IS=Táknamörk verða að vera heil tala.';
    begin
        if "Limit Type" = "Limit Type"::Tokens then
            if "Limit" <> Round("Limit", 1) then
                Error(WholeErr);
    end;
}
