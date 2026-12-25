namespace Origo.Bifrost.LanguageModels;

using Origo.Bifrost;

/// <summary>
/// Adds the language model code to the Bifrost Group. Users in the group chat with this model
/// unless their own user setup names a model.
/// </summary>
tableextension 10035452 "Bifrost Group LangModel ori" extends "Bifrost Group ori"
{
    fields
    {
        field(10035401; "Bifrost Language Model Code"; Code[20])
        {
            Caption = 'Bifrost Language Model Code', Comment = 'is-IS=Kóði Bifröst mállíkans';
            DataClassification = CustomerContent;
            AllowInCustomizations = AsReadWrite;
            TableRelation = "Bifrost Language Model ori";
        }
    }
}
