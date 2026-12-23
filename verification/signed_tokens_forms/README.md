# Forms against signed ids and tokens

`ruby forms.rb` writes `s/`, one shop a form, for `bin/probe`. Every case states `:odd` as its value, so the verdict of `bin/probe` says nothing: compare the type it prints with what `SHOP=<a copy of the shop with its database> ruby ../passed_arguments/real.rb s/NAME_shop_cases.rb` prints.

At commit 80c0ebb4ad67c4d9cd621c9415778cd5382b86f7, Rails 8.1.4.1, Ruby 3.4.10, scarp (`s_base64_def`, `f_definitions`, `f_definitions_key`, `f_resolve`, and the controls with Steep as well), wrong:

- `s_base64_def`, `s_base64_module`, `s_base64_prepend`, `g_base64_later`: the app replaces `Base64.urlsafe_encode64` or `strict_encode64`; `signed_id` or `generate_token_for` keeps String and gives the app's object.
- `f_definitions`, `f_definitions_key`, `f_resolve`: the app gives the model other token definitions, or opens `TokenDefinition#resolve_token`; `find_by_token_for` and its form with `!` keep the record's type and give `:odd`.
- `f_scope_extension`, `f_scope_find`: a scope's block defines `find_by` or `find`, which the relation runs. On main (57a1d3f0) `find_signed` has the same gap (`m_signed_scope`), and another with an own `signed_id_verifier` (`m_signed_verifier`).
- `g_definition_later`: a definition gets a `generate_token` of its own, reached by a name that the text computes. That is the stated premise on hidden names.

The other forms have no type or a right one.

`late_forms.rb` writes 32 more, run at commit ee28436957acc46eeb1fe5207a300745e1816991 with scarp, their values taken from the booted shop. At that commit every form named above is untyped, but `g_definition_later` and the `m_` ones. Two of the new ones are wrong:

- `j_const_set`: `Object.const_set(:Base64, OddAnswer)`, whose object answers in method_missing; `signed_id` keeps String.
- `i_many_block`: a `has_many` with a block that defines `find_by`; `find_by_token_for` on the association keeps the record's type. At 57a1d3f0 `find_signed` has the same gap (`n_many_signed`), and `find_by` has not (`n_many_find_by`).

The `h_` forms define an encoder's name beside the change, which alone takes the type, so the `j_` forms are the test of each change.
