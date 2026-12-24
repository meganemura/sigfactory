# Interfaces beside a def that stands behind, and hashes in an instance variable

`BUNDLE_GEMFILE=CHECKOUT/Gemfile ONLY=<name> V=1 ruby check_forms.rb CHECKOUT behind.rb` writes the signatures of one form and checks it; `ruby behind.rb` and `ruby held_hashes.rb` run the forms.

- `behind.rb`: a call that reaches the def behind though the text names the one in front (removed, refined, put on one object, below). Each is untyped.
- `held_hashes.rb`: a write of the variable from outside the class. Not seen: `def one.swap` and `def Desk.fill` in another class, `class << Desk`, and a class that a constant names (`Low = Class.new(Desk)`, then `class Low`). The interface stays true of every value there, and leaves out what the block of the hash asks of the key.
