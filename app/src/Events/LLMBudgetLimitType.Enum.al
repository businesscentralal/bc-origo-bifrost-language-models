namespace Origo.Bifrost.LanguageModels;

/// <summary>What a Budget Reached limit counts. Blank until chosen.</summary>
enum 10035456 "LLM Budget Limit Type ori"
{
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(1; Cost)
    {
        Caption = 'Cost', Comment = 'is-IS=Kostnaður';
    }
    value(2; Tokens)
    {
        Caption = 'Tokens', Comment = 'is-IS=Tókar';
    }
}
