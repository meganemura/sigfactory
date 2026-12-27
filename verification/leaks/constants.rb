# frozen_string_literal: true

# Run with bundle exec ruby verification/leaks/run.rb --constants.
module Constants
  SIGNATURE = <<~RBS
    module Shop
      class Card
      end
      class Desk
        def take: (Card item) -> untyped
      end
    end
  RBS

  SOURCE = <<~CODE
    module Shop
      class Card; end
      class Desk
        def take(item)
          raise TypeError unless ::Shop::Card === item
          item
        end
      end
    end
  CODE

  # Keep the original desk reachable even when its namespace changes.
  CHANGES = {
    assignment: "Shop::Card = Integer",
    root: "Shop = Module.new { const_set(:Desk, ::Shop::Desk); const_set(:Card, Integer) }",
    remove: "Shop.send(:remove_const, :Card); Shop::Card = Integer",
    replace: "Shop.const_set(:Card, Integer)",
    missing: "Shop.send(:remove_const, :Card); def Shop.const_missing(name) = Integer",
    reopen: "class Shop::Card; def self.===(item) = true; end",
    singleton: "class << Shop::Card; def ===(item) = true; end",
    define: "Shop::Card.define_singleton_method(:===) { |_item| true }",
    prepend: "Shop::Card.singleton_class.prepend(Module.new { def ===(item) = true })"
  }.freeze

  def self.control
    witness = "desk = Shop::Desk.new; card = Shop::Card.new; " \
              "desk.take(card).equal?(card) && (begin; desk.take(7); false; rescue TypeError; true; end)"
    Examples::Example.new("unchanged", SOURCE, SIGNATURE, 5, witness)
  end

  def self.cases
    CHANGES.to_a.product([nil, "test/change_test.rb", "Rakefile"]).map do |(name, change), path|
      files = { "lib/desk.rb" => SOURCE }
      if path
        files[path] = change
      else
        files["lib/desk.rb"] += change
      end
      load_change = path ? "load #{path.inspect}; " : ""
      witness = load_change + "Shop::Desk.new.take(7).equal?(7)"
      Examples::Example.new("#{name}/#{path || 'body'}", files, SIGNATURE, 5, witness)
    end
  end
end
