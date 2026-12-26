# frozen_string_literal: true

require "test_helper"
require "sigfactory/receivers"

# Whether a write by one class or module can land on the object a reader
# of another one reads, from what the caller knows of the hierarchy. A
# write is left out only where the hierarchy shows it lands elsewhere.
class ReceiversTest < Minitest::Test
  def hierarchy(parents: {}, modules: [], mixins: {}, closed: [], open: [], views: [], lineages: {})
    Sigfactory::Receivers.hierarchy(parents:, modules: modules.to_set, mixins:, closed: closed.to_set, open: open.to_set, views: views.to_set, lineages:)
  end

  def shared?(hierarchy, reader, writer) = Sigfactory::Receivers.shared?(hierarchy, reader, writer)

  def test_a_class_reader_shares_with_its_ancestors_and_descendants_only
    known = hierarchy(parents: { "Crate" => nil, "Box" => "Crate", "Tin" => "Box", "Jar" => "Crate" })
    assert shared?(known, "Box", "Crate")
    assert shared?(known, "Box", "Tin")
    assert shared?(known, "Box", "Box")
    refute shared?(known, "Box", "Jar")
  end

  def test_an_unknown_link_keeps_the_write
    known = hierarchy(parents: { "Box" => "Crate", "Jar" => "Lid" })
    assert shared?(known, "Box", "Jar")
    assert shared?(known, "Box", "Unknown")
  end

  def test_a_modules_code_runs_on_its_hosts
    known = hierarchy(parents: { "Box" => nil, "Jar" => nil, "Tin" => nil }, modules: %w[Sealer Labels],
                      mixins: { "Labels" => ["Sealer"], "Jar" => ["Labels"] })
    refute shared?(known, "Box", "Sealer")
    known = hierarchy(parents: { "Box" => nil, "Jar" => nil }, modules: %w[Sealer Labels],
                      mixins: { "Labels" => ["Sealer"], "Jar" => ["Labels"], "Box" => ["Labels"] })
    assert shared?(known, "Box", "Sealer")
  end

  def test_a_module_with_no_host_known_or_open_keeps_the_write
    known = hierarchy(parents: { "Box" => nil, "Jar" => nil }, modules: %w[Sealer], mixins: { "Jar" => ["Sealer"] })
    assert shared?(known, "Box", "Lonely")
    assert shared?(hierarchy(parents: { "Box" => nil }, modules: %w[Sealer]), "Box", "Sealer")
    open = hierarchy(parents: { "Box" => nil, "Jar" => nil }, modules: %w[Sealer], mixins: { "Jar" => ["Sealer"] }, open: %w[Sealer])
    assert shared?(open, "Box", "Sealer")
  end

  # A reader owned by a module runs on any class that mixes it in, so a
  # class's write is left out only when the class and every class below it
  # are closed and mix in only known modules other than the reader.
  def test_a_module_reader_shares_with_a_class_unless_the_class_is_closed_and_clear
    parents = { "Parse" => nil, "Note" => "Parse", "Record" => "Base" }
    clear = hierarchy(parents:, modules: %w[Tidy], mixins: { "Note" => ["Tidy"] }, closed: %w[Parse Note])
    refute shared?(clear, "Validations", "Parse")
    assert shared?(hierarchy(parents:, closed: %w[Parse]), "Validations", "Parse")
    assert shared?(hierarchy(parents:, closed: %w[Parse Note Record]), "Validations", "Record")
    assert shared?(hierarchy(parents:, closed: %w[Parse Note], mixins: { "Note" => ["Validations"] }), "Validations", "Parse")
    assert shared?(hierarchy(parents:, closed: %w[Parse Note], mixins: { "Note" => ["Unknown"] }), "Validations", "Parse")
    tidy = hierarchy(parents:, modules: %w[Tidy], mixins: { "Note" => ["Tidy"], "Tidy" => ["Validations"] }, closed: %w[Parse Note])
    assert shared?(tidy, "Validations", "Parse")
  end
  def test_every_object_runs_the_methods_of_the_roots
    known = hierarchy(parents: { "Box" => nil, "Object" => nil }, closed: %w[Object Box], modules: %w[Labels], mixins: { "Object" => ["Labels"] })
    %w[Object BasicObject].each do |root|
      assert shared?(known, "Box", root)
      assert shared?(known, "Unknown", root)
      assert Sigfactory::Receivers.related?(known.parents, "Box", root)
    end
    assert shared?(known, "Box", "Labels")
  end

  # A reader of `Box::<<self` reads from the class itself.
  def test_a_classs_own_object
    known = hierarchy(parents: { "Box" => nil, "Tin" => "Box", "Jar" => nil, "Module" => nil }, closed: %w[Box Tin Jar Module])
    %w[Module Class Object Box Tin].each { |writer| assert shared?(known, "Box::<<self", writer), writer }
    refute shared?(known, "Box::<<self", "Jar")
    refute shared?(known, "Box", "Module")
    refute shared?(known, "Unknown::<<self", "Jar")
  end

  # A helper that only the view classes mix in writes on a view, which is
  # no controller of the app's, even where the controller's ancestry above
  # the app is unknown. A module reader, and ActionView::Base where the app
  # opens it, still share.
  # A spec's `assign` writes on a view that no class of the texts names.
  def test_a_write_on_any_view_reaches_no_controller
    lineages = { "ActionController::Base" => %w[ActionController::Metal Object BasicObject] }
    shop = hierarchy(parents: { "ShopController" => "ActionController::Base", "Page" => "ActionView::Base", "Odd" => "Unknown" }, modules: %w[Tagging TagHelper],
                     mixins: { "ShopController" => ["Tagging"], "Views::ShopController" => ["TagHelper"] }, views: ["Views::ShopController"], lineages:)
    lands = ->(reader) { Sigfactory::Receivers.lands?(shop, reader, "ActionView::Base") }

    assert_equal [false, false], [lands.("ShopController"), lands.("Tagging")]
    assert_equal [true, true, true, true], [lands.("Page"), lands.("Odd"), lands.("TagHelper"), lands.("Views::ShopController")]
  end

  # The controllers below mix the concern in, and an object of the class
  # above them has none of it.
  def test_a_module_of_the_classes_below_is_in_no_object_of_the_class_itself
    parents = { "ShopController" => "ActionController::Base", "RowsController" => "ShopController", "Odd" => "Unknown", "ActionController::Base" => nil }
    mixins = { "RowsController" => ["Rows"], "Rows" => ["Inner"], "ShopController" => ["Above"], "Odd" => ["Odds"], "ShopController::<<self" => ["OfClass"] }
    shop = hierarchy(parents:, modules: %w[Rows Inner Above Odds OfClass Loose Nowhere], mixins:, open: %w[Loose])
    into = ->(klass, name) { Sigfactory::Receivers.mixed_into?(shop, klass, name) }

    assert_equal [false, false, false], %w[Rows Inner OfClass].map { into.("ShopController", _1) }
    assert_equal [true, true, true], %w[Rows Inner Above].map { into.("RowsController", _1) }
    assert_equal [true, true, true], %w[Loose Nowhere Object].map { into.("ShopController", _1) }
    assert into.("Unheard", "Rows"), "a class that nothing is known of"
    assert Sigfactory::Receivers.lands?(shop, "ShopController", "Rows"), "an object of a class below"
  end

  def test_a_helper_of_the_views_alone_writes_on_no_controller
    views = hierarchy(parents: { "ShopController" => "ActionController::Base", "LabelHelper" => nil }, modules: %w[TagHelper Tagging],
                      mixins: { "Views::ShopController" => ["TagHelper"] }, views: ["Views::ShopController"])
    refute shared?(views, "ShopController", "TagHelper")
    assert shared?(views, "Tagging", "TagHelper")
    opened = hierarchy(parents: { "ActionView::Base" => nil }, modules: %w[TagHelper], mixins: { "Views::ShopController" => ["TagHelper"] }, views: ["Views::ShopController"])
    assert shared?(opened, "ActionView::Base", "TagHelper")
    mixed = hierarchy(parents: { "ShopController" => "ActionController::Base" }, modules: %w[TagHelper],
                      mixins: { "Views::ShopController" => ["TagHelper"], "ShopController" => ["TagHelper"] }, views: ["Views::ShopController"])
    assert shared?(mixed, "ShopController", "TagHelper")
  end
end
