# Reads that a method Ruby calls by itself can change

`BUNDLE_GEMFILE=CHECKOUT/Gemfile ruby check_forms.rb CHECKOUT` runs `check` over the classes of `forms.rb`, where only `control` gives nil at run time (`ruby forms.rb` says so); `odd.rb` as a second argument reads each syntax the rule knows. `output_buffer_shop_cases.rb` is for `bin/probe`.

Condition found: the change is looked up by the method's name in every class, so a class whose `to_s` writes nothing gets a line where the `to_s` of another class writes a variable of the same name.
