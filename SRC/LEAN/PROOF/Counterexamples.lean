import CODE.LeanEdit

-- Evaluated examples, NOT universal theorems or proof premises.
-- The former zero-indent counterexample is now a regression: returns tab + x.
#eval indentText "\tx" 0
-- Still false: a blanket 80-character fill limit with unbreakable long words.
#eval (fillText (String.ofList (List.replicate 81 'x'))).length
-- Literal leading U+FEFF is decoded as a file marker, not document text.
#eval (decodeDocumentData "" (some (encodeDocument {} "\uFEFFx"))).toOption.map (·.text)
