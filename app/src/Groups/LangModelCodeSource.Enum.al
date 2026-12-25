namespace Origo.Bifrost.LanguageModels;

/// <summary>Where the effective Language Model Code of a user comes from.</summary>
enum 10035452 "LangModel Code Source ori"
{
    Extensible = false;

    value(0; None)
    {
        Caption = 'None', Comment = 'is-IS=Ekkert';
    }
    value(1; User)
    {
        Caption = 'User', Comment = 'is-IS=Notandi';
    }
    value(2; Group)
    {
        Caption = 'Group', Comment = 'is-IS=Hópur';
    }
    value(3; "Default")
    {
        Caption = 'Default', Comment = 'is-IS=Sjálfgefið';
    }
}
