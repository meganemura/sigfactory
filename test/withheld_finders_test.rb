# frozen_string_literal: true

require "test_helper"
require "sigfactory/contracts"

# The finders of a model's relation, its association relation, its
# collection, and its own object are typed by the contract that stands
# on their bodies, and the query methods sigfactory writes itself do not
# write them there: where the contract does not stand, the finder is
# untyped, with the reason.
class WithheldFindersTest < Minitest::Test
  FINDERS = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/record_finders: ") }
  TAKE = "ActiveRecord::FinderMethods#take@0"

  def lines(facts) = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, FINDERS).fetch("order.rbs").lines.grep(/def (?:self\.)?take:/)

  def test_a_standing_contract_types_take
    assert_equal ["  def self.take: () -> ::Order? | (::Integer) -> ::Array[::Order]\n",
                  "  def take: () -> ::Order? | (::Integer) -> ::Array[::Order]\n",
                  "  def take: () -> ::Order? | (::Integer) -> ::Array[::Order]\n",
                  "  def take: () -> ::Order? | (::Integer) -> ::Array[::Order]\n"], lines(Shop.facts)
  end

  def test_another_body_leaves_take_untyped_and_says_why
    changed = Shop.facts.with(bodies: Shop.facts.bodies.map { _1.key == TAKE ? _1.with(digest: "0" * 64) : _1 })
    untyped = "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped\n"
    assert_equal ["  def self.take: #{untyped}", "  def take: #{untyped}", "  def take: #{untyped}", "  def take: #{untyped}"], lines(changed)
    reasons = Sigfactory::Signatures.untyped(changed, Shop.declarations, Shop.outlines, FINDERS)
                                    .filter_map { |owner, entry| owner if entry.subject.match?(/\Amethod (?:self\.)?take\z/) }
    assert_equal %w[Order Order::ActiveRecord_AssociationRelation Order::ActiveRecord_Associations_CollectionProxy Order::ActiveRecord_Relation], reasons.select { _1.start_with?("Order") }.sort
  end

  def test_the_raising_finder_needs_both_bodies
    [TAKE, "ActiveRecord::FinderMethods#take!@0"].each do |key|
      changed = Shop.facts.with(bodies: Shop.facts.bodies.map { _1.key == key ? _1.with(digest: "0" * 64) : _1 })
      text = Sigfactory::Signatures.of(changed, Shop.declarations, Shop.outlines, FINDERS).fetch("order.rbs")
      assert_equal 4, text.lines.grep(/def (?:self\.)?take!: .* -> untyped$/).size
      assert_equal 4, text.lines.grep(/def (?:self\.)?first!: \(\) -> ::Order$/).size
      assert_equal lines(Shop.facts), lines(changed) unless key == TAKE
      reasons = Sigfactory::Signatures.untyped(changed, Shop.declarations, Shop.outlines, FINDERS)
                                      .filter_map { |owner, entry| owner if entry.subject.match?(/\Amethod (?:self\.)?take!\z/) }
      assert_equal %w[Order Order::ActiveRecord_AssociationRelation Order::ActiveRecord_Associations_CollectionProxy Order::ActiveRecord_Relation], reasons.select { _1.start_with?("Order") }.sort
    end
  end

  # Without the contract, the registry writes the finders as before.
  def test_with_no_contract_the_registry_types_take
    text = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, []).fetch("order.rbs")
    assert_equal 4, text.lines.grep(/^  def (?:self\.)?find: .* -> ::Order$/).size
    assert_includes text, "  def take: () -> ::Order?\n          | (::Integer) -> ::Array[::Order]\n"
  end

  def test_a_grouped_default_scope_withholds_find_on_all_receivers
    grouped = Shop.facts.with(models: Shop.facts.models.map do |model|
      next model unless model.name == "Order"

      model.with(untyped: model.untyped + [Sigfactory::Facts::Untyped.new(subject: "grouped relation", reason: "grouped default", fix: nil, library: nil)])
    end)
    text = Sigfactory::Signatures.of(grouped, Shop.declarations, Shop.outlines, FINDERS).fetch("order.rbs")
    assert_equal 4, text.lines.grep(/^  def (?:self\.)?find: .* -> untyped$/).size
    refute_match(/^  def (?:self\.)?find: .* -> ::Order$/, text)
    RBS::Parser.parse_signature(text)
  end

  # A grouped proxy may extend the association relation, so the finder the
  # contract types there stays untyped, and the registry does not put the
  # type back when the contract is absent. Association scoping can also
  # project partial rows on the class and its ordinary relation.
  def test_a_grouped_proxy_leaves_the_association_finder_untyped
    grouped = Shop.facts.with(models: Shop.facts.models.map do |model|
      next model unless model.name == "Order"

      model.with(untyped: model.untyped + [Sigfactory::Facts::Untyped.new(subject: "grouped proxy", reason: "a scope ends with group", fix: nil, library: nil)])
    end)
    untyped = "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"
    [FINDERS, []].each do |contracts|
      text = Sigfactory::Signatures.of(grouped, Shop.declarations, Shop.outlines, contracts).fetch("order.rbs")
      assert_match(/def id: \(\) -> \(?::Order::Id\?\)?$/, text.lines.grep(/def id:/).first.to_s)
      %w[select pluck].each do |read|
        assert_equal 4, text.lines.grep(/^  def (?:self\.)?#{read}: .* -> untyped$/).size, read
      end
      associated = text[/^class ::Order::ActiveRecord_AssociationRelation .*?^end$/m]
      proxy = text[/^class ::Order::ActiveRecord_Associations_CollectionProxy .*?^end$/m]
      relation = text[/^class ::Order::ActiveRecord_Relation .*?^end$/m]
      assert_includes associated, "  def find: #{untyped}\n"
      assert_includes proxy, "  def find: #{untyped}\n"
      assert_includes relation, "  def find: #{untyped}\n"
      assert_includes text, "  def self.find: #{untyped}\n"
      assert_includes associated, "  def take: #{untyped}\n"
      assert_includes proxy, "  def take: #{untyped}\n"
      assert_includes relation, "  def take: #{untyped}\n"
      names = %w[first first! last last! take take! find_by find_by! find_signed]
      names << "sole" if ENV["SIGFACTORY_RELATION_READS"] == "1"
      names.each do |name|
        assert_equal 4, text.lines.grep(/^  def (?:self\.)?#{Regexp.escape(name)}: .* -> untyped$/).size, name
      end
      RBS::Parser.parse_signature(text)
    end
    writer = Sigfactory::Signatures::Writer.new(grouped, Shop.declarations, Shop.outlines, FINDERS, files: false)
    %w[Order::<<self Order::ActiveRecord_Relation Order::ActiveRecord_AssociationRelation Order::ActiveRecord_Associations_CollectionProxy].each do |owner|
      assert_includes writer.unanswered(owner), "take"
      refute_includes writer.answered(owner).map(&:first), "take"
    end
    reasons = Sigfactory::Signatures.untyped(grouped, Shop.declarations, Shop.outlines, FINDERS)
                                    .filter_map { |owner, entry| owner if entry.subject == "method take" }
    assert_includes reasons, "Order::ActiveRecord_AssociationRelation"
    assert_includes reasons, "Order::ActiveRecord_Associations_CollectionProxy"
    assert_includes reasons, "Order::ActiveRecord_Relation"
  end

  # Active Record looks for a subclass's current scope on its superclasses,
  # and a variable of the superclass holds the subclass's records.
  def test_a_grouped_scope_reaches_the_models_of_one_table
    mark = lambda do |name|
      models = Shop.facts.models.map do |model|
        next model unless model.name == name

        model.with(untyped: model.untyped + [Sigfactory::Facts::Untyped.new(subject: "grouped proxy", reason: "grouped scope", fix: nil, library: nil)])
      end
      Sigfactory::Signatures.of(Shop.facts.with(models: models), Shop.declarations, Shop.outlines, FINDERS)
    end
    read = ->(texts, file) { texts.fetch(file)[/^  def id: .*$/] }
    found = ->(texts, file) { texts.fetch(file)[/^  def self\.find: .*$/].end_with?("-> untyped") }

    above = mark.call("Coupon")
    assert_equal ["  def id: () -> ::Integer?"] * 2, [read.call(above, "coupon.rbs"), read.call(above, "gift_coupon.rbs")]
    assert_equal [true, true], [found.call(above, "coupon.rbs"), found.call(above, "gift_coupon.rbs")]

    below = mark.call("GiftCoupon")
    assert_equal ["  def id: () -> ::Integer?"] * 2, [read.call(below, "coupon.rbs"), read.call(below, "gift_coupon.rbs")]
    assert_equal [false, true], [found.call(below, "coupon.rbs"), found.call(below, "gift_coupon.rbs")]
    assert_equal "  def id: () -> ::Integer", read.call(below, "line_item.rbs")
  end
end
