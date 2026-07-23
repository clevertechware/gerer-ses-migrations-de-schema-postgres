-- Une migration de données n'est en général pas réversible proprement : on
-- peut remettre la colonne à NULL, mais les valeurs générées sont perdues.
UPDATE users SET email = NULL;
