# An initializer, which the check does not read, gives a class method a computed name,
# so it is allocate, which runs no initialize. Every caller in the checked files
# spells one.
# Only a booted app takes the callers its code shows as all there are, and one
# such place holds back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => <<~RUBY,
      class Crating
        def self.build(on, name) = on.public_send(name)
        def self.crate = build(Crate, :new)
      end
    RUBY
    "config/initializers/crating.rb" => "Rails.application.config.to_prepare { $crate = Crating.build(Crate, %w[al locate].join) }\n"
  }
}.freeze
CASES = [
  ["a crate built by a name an initializer gives", nil, "nil", "Crate#size"]
].freeze
