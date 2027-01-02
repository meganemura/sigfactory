# frozen_string_literal: true

require "test_helper"

# The RBS the shop's facts give: the committed files are exactly what
# Signatures writes, and they validate. The shop has no RBS collection, so
# its signatures hold every class of Rails it leans on; `collected` is
# what the same shop gets with a collection, where the Rails signatures
# declare those classes and sigfactory writes around them.
class SignaturesTest < Minitest::Test
  def test_view_includes_a_reopened_gem_helper_only_when_it_can_stand_alone
    names = %w[BadgeHelper GenericHelper RestrictedHelper DynamicHelper MixedHelper]
    outside = names.map do |name|
      badge = Sigfactory::Facts::Method.new(name: "badge", singleton: false, visibility: "public", parameters: [])
      methods = name == "DynamicHelper" ? [] : [badge]
      mod = Shop.facts.namespace("MoneyHelper").with(name:, self_type: nil, includes: [], defined_methods: methods)
      Sigfactory::Facts::Outside.new(library: "badges", namespace: mod)
    end
    hand = <<~RBS
      module BadgeHelper
        def badge: () -> String
      end
      module DynamicHelper
        def badge: () -> String
      end
      module MixedHelper
        include DynamicHelper
      end
      module GenericHelper[A]
      end
      module RestrictedHelper : String
      end
      module MoneyHelper : ActionView::Base
      end
    RBS
    declared = Sigfactory::Declarations.new.add(RBS::Parser.parse_signature(hand).last, app: true)
    facts = Shop.facts.with(outside: Shop.facts.outside + outside)
    writer = Sigfactory::Signatures.reading(facts, declared, Shop.outlines, [])
    text = writer.send(:view_class, "::CartView", [*names, "MoneyHelper"], [], [], [])
    assert_equal ["  include ::MoneyHelper", "  include ::BadgeHelper"], text.lines.grep(/include/).map(&:chomp)
  end

  def test_a_class_that_includes_a_module_cannot_be_its_self_type
    base = Sigfactory::Facts::Namespace.new(name: "LibraryBase", kind: "class", superclass: nil, includes: [], extends: [], self_type: nil, constants: [],
                                            record: nil, url_helpers: nil, generated_methods: [], mailer_prefixes: [], mailer_actions: [], prepends: [],
                                            gem_methods: [], defined_methods: [])
    parcel = base.with(name: "Parcel", superclass: "LibraryBase", includes: ["Labelled"])
    crate = base.with(name: "Crate", superclass: "Parcel", includes: ["Labelled"])
    outlines = Sigfactory::Outline.of("module Labelled\n  def label = 1\nend\n")
    hand = { "sig/package.rbs" => "class Parcel\n  def weight: () -> Integer\nend\n" }
    write = lambda do |classes|
      outside = classes.map { Sigfactory::Facts::Outside.new(library: "pack", namespace: _1) }
      written_with(hand, facts: Shop.facts.with(outside: outside, patches: [], namespaces: []), outlines: outlines)
    end
    files = write.call([base, parcel, crate])
    assert_includes files.fetch("parcel.rbs"), "  include ::Labelled\n"
    assert_includes files.fetch("labelled.rbs"), "module ::Labelled : ::LibraryBase\n"
    assert_includes write.call([parcel, crate]).fetch("labelled.rbs"), "module ::Labelled\n"
    assert_includes write.call([base, parcel, crate.with(superclass: "LibraryBase")]).fetch("labelled.rbs"), "module ::Labelled : ::LibraryBase\n"
  end

  def test_optional_attribute_names_are_valid_when_wrapped_again
    %w[String ::String Order::Id ::Order::Id bool].each do |name|
      [name, "#{name}?"].each do |input|
        type = Sigfactory::Signatures.optional(input)
        assert_equal "#{name}?", type
        RBS::Parser.parse_signature("class Value\n  def value_was: () -> #{type}\nend\n")
      end
    end
    assert_equal "(String | Integer?)?", Sigfactory::Signatures.optional("String | Integer?")
  end

  def written = @written ||= Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines)
  def collected = @collected ||= Sigfactory::Signatures.of(Shop::Collection.facts, Shop::Collection.declarations, Shop.outlines)
  def order = written.fetch("order.rbs")

  # Whether a name that a text opens is no controller's, as the rule on what a
  # controller's action gives asks it.
  def test_what_kind_a_name_is_of
    writer = Sigfactory::Signatures::Writer.new(Shop.facts, Shop.declarations, [], [], files: false)
    { "Order" => "class", "ReceiptMailer" => "controller", "ReceiptMailer::HelperMethods" => "module", "String" => "class", "Comparable" => "space", "Object" => nil, "ActionMailer::Base" => nil, "ActionController::Base" => nil, "Nobody" => nil }.each do |name, kind|
      assert_equal [name, kind], [name, writer.own_kind(name)]
    end
  end

  def test_controller_render_requires_a_namespace_to_emit_on
    rows = %w[LocalController EngineController].map do |name|
      { "controller" => name, "templates" => "bot", "partials" => "bot" }
    end
    routes = rows.map { { "controller" => _1.fetch("controller"), "names" => ":id", "parameters" => "RouteParams" } }
    facts = Shop.facts.with(expansions: (Shop.facts.expansions || {}).merge("controller_renders" => rows, "route_parameters" => routes, "controller_helpers" => [{ "controller" => "LocalController" }]))
    outlines = Sigfactory::Outline.of("class LocalController; end")
    writer = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, outlines)
    assert writer.controller_renders?("LocalController")
    refute writer.controller_renders?("EngineController")
    refute writer.controller_renders?("Order")
    assert writer.route_parameters?("LocalController")
    refute writer.route_parameters?("EngineController")
    assert writer.answers_on?("LocalController", false, "ActionController::StrongParameters")
    refute writer.answers_on?("LocalController", false, "ActionController::Helpers")
  end

  # What the signatures would be if the app's own files were these.
  def written_with(app, outlines: Shop.outlines, collection: false, facts: nil, contracts: [], untyped: false, written: {})
    Dir.mktmpdir do |dir|
      app.each { Probe.write(dir, _1, _2) }
      shop, library = collection ? [Shop::Collection.facts, Shop::Collection.library] : [Shop.facts, Shop.library]
      declared = Sigfactory::Declarations.read(dir, [library])
      next Sigfactory::Signatures.untyped(facts || shop, declared, outlines, contracts, written:) if untyped

      Sigfactory::Signatures.of(facts || shop, declared, outlines, contracts, written:)
    end
  end

  # Compare the names in the actual checker annotations with the
  # declarations read or written for the same application.
  def test_the_shop_declares_the_receivers_named_in_checker_annotations
    declared = Sigfactory::Declarations.read(Shop::DIR, [Shop.library])
    readers = Sigfactory::Signatures.known(Shop.facts, declared, Shop.outlines, checking: true)
    texts = Shop.checked.to_h do |path|
      source = File.read(File.join(Shop::DIR, path))
      [path, Sigfactory::Implements.annotate(source, *readers, path)]
    end
    written.each_value { |text| declared.add(RBS::Parser.parse_signature(text).last) }
    names = texts.flat_map do |path, text|
      text.lines.flat_map do |line|
        note = line[/# @(?:implements |type self: )(.+)$/, 1]
        next [] unless note

        note.scan(/::[A-Z_]\w*(?:::[A-Z_]\w*)*/).map { |name| [path, name.delete_prefix("::")] }
      end
    end
    refute_empty names
    assert_empty names.reject { |_, name| declared.declared?(name) }
  end

  # The endpoints of a Grape API, in RBS alone: a class for each set of
  # helpers, one that answers every helper for the blocks a note has no
  # place in, and one for each route whose params have types.
  def test_the_endpoints_of_a_grape_api
    method = Sigfactory::Facts::Method.new(name: "shopper", singleton: false, visibility: "public", parameters: [], attribute_writer: false)
    param = ->(name, type, null, reason = nil) { Sigfactory::Facts::EndpointParam.new(name: name, type: type, nil: null, reason: reason) }
    endpoints = Sigfactory::Facts::Endpoints.new(
      helpers: [Sigfactory::Facts::EndpointHelpers.new(modules: [], defined_methods: [method]), Sigfactory::Facts::EndpointHelpers.new(modules: [], defined_methods: [])],
      places: [["app/api/orders_api.rb", 3, 0], ["app/api/orders_api.rb", 9, 0], ["app/api/health_api.rb", 2, 1]].map { |path, line, set| Sigfactory::Facts::EndpointPlace.new(path: path, line: line, helpers: set) },
      files: ["app/api/orders_api.rb"],
      scopes: ["OrdersApi"],
      inputs: [Sigfactory::Facts::EndpointInput.new(declared: true, path: "app/api/orders_api.rb", line: 9, reason: nil,
        params: [param.call("id", "::Integer", false), param.call("note", "::String", true), param.call("late", nil, true, "its default is worked out on each request")]),
        Sigfactory::Facts::EndpointInput.new(declared: false, path: "app/api/health_api.rb", line: 2, reason: "health_api.rb:3 may write any param", params: [])],
      entities: [], answering: []
    )
    facts = Shop.facts.with(endpoints: endpoints)
    app = Shop.app_signatures.merge("sig/grape.rbs" => <<~RBS)
      module Grape
        class Endpoint
          def params: () -> untyped
        end
        module Validations
          class ParamsScope
          end
        end
      end
      module ActiveSupport
        class HashWithIndifferentAccess < Hash[untyped, untyped]
        end
      end
    RBS
    assert_equal <<~RBS, written_with(app, facts: facts).fetch("_endpoints.rbs").lines.drop(1).join
      module ::Sigfactory
      end

      class ::Sigfactory::AnyEndpoint < ::Grape::Endpoint
        def shopper: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped
      end

      module ::Sigfactory::Endpoints
      end

      class ::Sigfactory::Endpoints::Helpers1 < ::Grape::Endpoint
        def self.params: (*untyped, **untyped) ?{ (?) [self: ::Grape::Validations::ParamsScope] -> untyped } -> untyped
        def shopper: () ?{ (?) -> untyped } -> untyped
      end

      class ::Sigfactory::Endpoints::Params1 < ::ActiveSupport::HashWithIndifferentAccess
        %a{pure}
        def []: (:id | "id") -> ::Integer
              | (:note | "note") -> ::String?
              | (untyped key) -> untyped
      end

      class ::Sigfactory::Endpoints::Route1 < ::Sigfactory::Endpoints::Helpers1
        %a{pure}
        def params: () -> ::Sigfactory::Endpoints::Params1
        def declared: (::Sigfactory::Endpoints::Params1) -> ::Sigfactory::Endpoints::Params1
      end
    RBS
    left = written_with(app, facts: facts, untyped: true).select { |owner, _| owner.to_s.start_with?("app/api") }.map { |owner, row| "#{owner} #{row.subject}: #{row.reason}" }
    assert_equal ["app/api/orders_api.rb:9 params[:late]: its default is worked out on each request", "app/api/health_api.rb:2 params: health_api.rb:3 may write any param"].sort, left.sort
    replaced = { "Grape::Endpoint#declared" => "extras/late.rb:2" }
    refute_includes written_with(app, facts: facts, written: replaced).fetch("_endpoints.rbs"), "def declared:"
    # What another text of the app writes takes the type of its key, or all.
    late = { "Grape::Endpoint#params id" => "extras/late.rb:2" }
    assert_includes written_with(app, facts: facts, written: late).fetch("_endpoints.rbs"), "def []: (:note | \"note\") -> ::String?\n"
    refute_includes written_with(app, facts: facts, written: { "Grape::Endpoint#params *" => "lib/late.rake:2" }).fetch("_endpoints.rbs"), "Params1"
    # A route still needs its helpers after losing its last typed key.
    # The next route must keep its own number and its own parameter.
    first, second = endpoints.inputs
    first = first.with(params: first.params.take(1))
    second = second.with(reason: nil, params: [param.call("other", "::String", false)])
    pair = facts.with(endpoints: endpoints.with(inputs: [first, second]))
    Dir.mktmpdir do |dir|
      app.each { Probe.write(dir, _1, _2) }
      declared = Sigfactory::Declarations.read(dir, [Shop.library])
      _, _, receiver = Sigfactory::Signatures.known(pair, declared, Shop.outlines, checking: true)
      pair.endpoints.inputs.each.with_index(1) do |route, number|
        assert_equal "::Sigfactory::Endpoints::Route#{number}", receiver.call("<endpoint:#{route.path}:#{route.line}>")
      end
    end
    { "*" => [], "id" => [2], "other" => [1], "absent" => [1, 2] }.each do |key, typed|
      text = written_with(app, facts: pair, written: { "Grape::Endpoint#params #{key}" => "script/log.rb:2" }).fetch("_endpoints.rbs")
      [1, 2].each do |number|
        parent = number == 1 ? "Sigfactory::Endpoints::Helpers1" : "Grape::Endpoint"
        assert_includes text, "class ::Sigfactory::Endpoints::Route#{number} < ::#{parent}\n"
        assert_equal typed.include?(number), text.include?("class ::Sigfactory::Endpoints::Params#{number} "), key
      end
    end
    reasons = written_with(app, facts: facts, untyped: true, written: late).map { |_, row| "#{row.subject}: #{row.reason}" }
    assert_includes reasons, "params[:id]: extras/late.rb:2 writes it"
    assert_nil written_with(Shop.app_signatures, facts: facts)["_endpoints.rbs"], "nothing declares Grape::Endpoint"
    assert_equal endpoints, Sigfactory::Facts.parse(JSON.generate(facts.to_h)).endpoints if Sigfactory::Facts.respond_to?(:parse)
  end

  # The object of `present x, with: Entity` is held to what the entity
  # reads: an interface for each entity, and an overload of present for
  # each of them. A name that a class of the app keeps private is left out.
  def test_the_entities_of_a_grape_api
    read = ->(name, using: nil, type: nil) { Sigfactory::Facts::EntityRead.new(name: name, using: using, type: type, record: false) }
    entity = ->(name, reads, superclass: "Grape::Entity") { Sigfactory::Facts::Entity.new(name: name, superclass: superclass, reason: nil, reads: reads) }
    endpoints = Sigfactory::Facts::Endpoints.new(
      helpers: [Sigfactory::Facts::EndpointHelpers.new(modules: [], defined_methods: [])], places: [Sigfactory::Facts::EndpointPlace.new(path: "app/api/orders_api.rb", line: 3, helpers: 0)],
      files: ["app/api/orders_api.rb"], scopes: [], inputs: [], answering: [],
      entities: [entity.call("CustomerEntity", [read.call("email", type: "String")]), entity.call("NoneEntity", []), entity.call("BaseEntity", []),
        entity.call("OrderEntity", [read.call("customer", using: "CustomerEntity"), read.call("lines", using: "NoneEntity"), read.call("paid", type: "Boolean"), read.call("total", type: "integer")], superclass: "BaseEntity")]
    )
    facts = Shop.facts.with(endpoints: endpoints)
    app = Shop.app_signatures.merge("sig/grape.rbs" => "module Grape\n  class Endpoint\n  end\n  class Entity\n  end\nend\n" + %w[CustomerEntity NoneEntity BaseEntity OrderEntity].map { "class #{_1} < Grape::Entity\nend\n" }.join)
    text = written_with(app, facts: facts).fetch("_endpoints.rbs")
    assert_equal <<~RBS, text[/^interface ::Sigfactory::Entities::_OrderEntity.*?^end\n/m].gsub("::Sigfactory::Entities::", "")
      interface _OrderEntity
        def customer: () -> (_CustomerEntity | ::Hash[untyped, untyped] | ::OpenStruct | nil | _Many[(_CustomerEntity | ::Hash[untyped, untyped] | ::OpenStruct | nil | _Many[(_CustomerEntity | ::Hash[untyped, untyped] | ::OpenStruct | nil)])])
        def lines: () -> untyped
        def paid: () -> (bool | nil)
        def total: () -> (::Integer | ::ActiveSupport::Duration | nil)
      end
    RBS
    present = text[/^class ::Grape::Endpoint\n.*?^end\n/m].to_s
    assert_equal %w[CustomerEntity CustomerEntity OrderEntity OrderEntity NoneEntity], present.scan(/with: singleton\(::(\w+)\)/).flatten, "BaseEntity would take the calls of OrderEntity"
    RBS::Parser.parse_signature(text)
    assert_equal endpoints, Sigfactory::Facts.parse(JSON.generate(facts.to_h)).endpoints if Sigfactory::Facts.respond_to?(:parse)
  end

  # What the signatures would be if the shop's test folder held only these
  # files.
  def written_from(*sources) = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, sources.flat_map { Sigfactory::Outline.of(_1) })

  # The same for the shop with a collection.
  def collected_from(*sources) = Sigfactory::Signatures.of(Shop::Collection.facts, Shop::Collection.declarations, sources.flat_map { Sigfactory::Outline.of(_1) })

  # What the shop's own signature files declare over the core signatures
  # alone, as in an app with no RBS collection.
  def bare
    loader = RBS::EnvironmentLoader.new
    %w[date bigdecimal].each { loader.add(library: _1, version: nil) }
    Sigfactory::Declarations.read(Shop::DIR, [loader])
  end

  # In an app with no RBS collection, nothing declares the generic modules
  # and the alias that the Rails signatures have. A name that nothing
  # declares stops the checker at the signature, before it reads a line of
  # the app, so a model's signature names none of them. The columns stay
  # closed: where the alias stood, the classes it stands for are written.
  def test_a_model_names_nothing_of_rails_that_no_signature_declares
    order = Sigfactory::Signatures.of(Shop.facts, bare, Shop.outlines).fetch("order.rbs")
    refute_match(/ClassMethods\[|Relation::Methods|Arel::Nodes::t\b|HashWithIndifferentAccess\[/, order)
    assert_includes order, "  def self.statuses: () -> ::ActiveSupport::HashWithIndifferentAccess\n"
    assert_includes order, "class ::Order::ActiveRecord_Relation < ::ActiveRecord::Relation\n  include ::Enumerable[::Order]\n\n"
    assert_includes order, "  def self.sum: (:id | :customer_id | :coupon_id | :status | :total | :placed_at | :note | :created_at | :updated_at | :remark " \
                           "| ::String | ::Arel::Nodes::Node | ::Arel::Attributes::Attribute column) -> untyped\n"
    RBS::Parser.parse_signature(order)
  end

  # An app that names a collection and has not installed it yet gets the
  # signatures the collection fits, so the install rewrites none of them.
  # The facts of such an app hold no class outside it.
  def test_a_collection_that_is_named_and_not_there_is_written_for
    order = Sigfactory::Signatures.of(Shop.facts.with(outside: nil), bare, Shop.outlines).fetch("order.rbs")
    assert_includes order, "  extend ::ActiveRecord::Base::ClassMethods[::Order, (::Order::ActiveRecord_Relation | ::Order::ActiveRecord_AssociationRelation), ::Order::Id]\n"
    assert_includes order, "  def self.statuses: () -> ::ActiveSupport::HashWithIndifferentAccess[::String, untyped]\n"
    assert_includes order, "  include ::ActiveRecord::Relation::Methods[::Order, ::Order::Id]\n"
    assert_includes order, "| ::String | ::Arel::Nodes::t column) -> untyped\n"
  end

  # A select whose first column is the key gives the relation its receiver's
  # queries give; any other form is untyped, since a record with no id is
  # not what the relation's type says.
  def test_a_select_with_the_key_first_gives_the_relation
    either = "(::Order::ActiveRecord_Relation | ::Order::ActiveRecord_AssociationRelation)"
    selects = order.scan(/^  def (?:self\.)?select: \(:id key, \*\((:id \| [^)]*)\) columns\) -> (.*)\n +\| \(\*\(.*\)\) -> untyped$/)
    assert_equal [either, "::Order::ActiveRecord_Relation", "::Order::ActiveRecord_AssociationRelation", "::Order::ActiveRecord_AssociationRelation"], selects.map(&:last)
    selects.each { |columns, _| refute_includes columns, "::String" }
  end

  def test_enum_database_default_only_changes_the_old_side
    models = Shop.facts.models.map do |model|
      next model unless model.name == "Order"

      model.with(attributes: model.attributes.map { |a| a.name == "status" ? a.with(original: "::Integer") : a })
    end
    facts = Shop.facts.with(models: models)
    order = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines).fetch("order.rbs")
    labels = '"pending" | "paid" | "shipped"'
    current = "(#{labels})?"
    previous = "(#{labels} | ::Integer)?"
    assert_includes order, "def status: () -> #{current}"
    %w[status_was status_previously_was status_in_database status_before_last_save].each do |name|
      assert_includes order, "def #{name}: () -> #{previous}"
    end
    %w[status_change status_change_to_be_saved status_previous_change saved_change_to_status].each do |name|
      assert_includes order, "def #{name}: () -> [#{previous}, #{current}]?"
    end
  end

  # One text that reads a value from before a change takes the type of the
  # model's select away, and leaves the other models alone.
  def test_a_value_from_before_a_change_keeps_the_select_untyped
    rbs = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, written: { "earlier values Order" => "app/models/order.rb:3" })
    refute_match(/def (self\.)?select: \(:id key/, rbs.fetch("order.rbs"))
    assert_match(/def self\.select: \(:id key/, rbs.fetch("customer.rbs"))
  end

  def test_a_list_of_many_models_keeps_the_select_of_each_untyped
    rbs = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, written: { "listed Order" => "db/migrate/1_a.rb:3" })
    refute_match(/def (self\.)?select: \(:id key/, rbs.fetch("order.rbs"))
    assert_match(/def self\.select: \(:id key/, rbs.fetch("customer.rbs"))
  end

  # merge brings the other relation's extending modules into the copy, so
  # only a relation of a model nothing extends gives the receiver's relation;
  # the shop's orders are extended by a scope's block and two associations.
  def test_merge_takes_a_relation_of_a_model_nothing_extends
    comment = written.fetch("comment.rbs")
    assert_match(/^  def merge: \(::Sigfactory::Unextended other\) -> ::Comment::ActiveRecord_Relation\n +\| \(untyped other\) -> untyped$/, comment)
    assert_match(/^  def merge: \(::Sigfactory::Unextended other\) -> ::Comment::ActiveRecord_AssociationRelation$/, comment)
    relations = comment.scan(/^class ::Comment::ActiveRecord_\w+ < [^\n]*\n(?:  [^\n]*\n)*?  include ::Sigfactory::Unextended$/)
    assert_equal 3, relations.size
    order = written.fetch("order.rbs")
    refute_includes order, "include ::Sigfactory::Unextended"
    assert_includes order, "def merge: (::Sigfactory::Unextended other) -> ::Order::ActiveRecord_Relation"
  end

  def test_collections_reach_subclasses_but_disable_joins_needs_the_exact_target
    order = Shop.facts.model("Order")
    items = order.associations.find { _1.name == "line_items" }
    target = Shop.facts.model(items.model).with(untyped: [], associations: [])
    child = target.with(name: "SpecialItem", superclass: target.name)
    plain = items.with(extensions: [], disable_joins: false)
    other = order.with(name: "OtherOrder", associations: [items.with(extensions: ["UnknownExtension"], disable_joins: true)])
    models = [order.with(associations: [plain], untyped: []), other, target, child]
    relations = Sigfactory::ExtendedRelations.new(Shop.facts.with(models: models))
    assert relations.association?(child, ["total"])
    assert relations.joinless?(target)
    refute relations.joinless?(child)
    refute relations.association?(order, ["total"])
  end

  def test_merge_stays_untyped_where_an_association_may_do_more_than_add_names
    written = lambda do |extended|
      models = Shop.facts.models.map do |model|
        model.with(associations: model.associations.map { _1.collection && _1.model == "Comment" ? _1.with(extensions: ["OrderListing"], extended: extended) : _1 })
      end
      Sigfactory::Signatures.of(Shop.facts.with(models: models), Shop.declarations, Shop.outlines).fetch("comment.rbs")
    end
    assert_includes written.(false), "include ::Sigfactory::Unextended"
    refute_includes written.(true), "include ::Sigfactory::Unextended"
  end

  def test_the_committed_signatures_are_what_the_facts_give
    Shop.ruby!(self)
    committed = Dir.glob("**/*.rbs", base: File.join(Shop::DIR, "sig/sigfactory")).sort.to_h do |path|
      [path, File.read(File.join(Shop::DIR, "sig/sigfactory", path))]
    end
    # The shop runs the contracts the gem ships, as `sigfactory rbs` does.
    assert_equal committed, Sigfactory::Signatures.of(Shop.run_facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped, written: Shop.written, calls: Shop.module_calls)
  end

  # With no collection, the signatures stand on Ruby's own alone: the core
  # and the standard libraries the booted shop said it can call.
  def test_the_signatures_validate_with_no_signature_of_rails
    Dir.mktmpdir do |dir|
      written.each { Probe.write(dir, File.join("sigfactory", _1), _2) }
      Shop.app_signatures.each { Probe.write(dir, File.join("app", File.basename(_1)), _2) }
      libraries = (Shop.facts.libraries&.loaded || []).flat_map { ["-r", _1] }
      out, status = Open3.capture2e(RbConfig.ruby, Gem.bin_path("rbs", "rbs"), *libraries, "-I", dir, "validate")
      assert status.success?, out
    end
  end

  def test_the_signatures_validate_against_the_rails_signatures
    Dir.mktmpdir do |dir|
      collected.each { Probe.write(dir, File.join("sigfactory", _1), _2) }
      Shop.app_signatures.each { Probe.write(dir, File.join("app", File.basename(_1)), _2) }
      FileUtils.cp(Shop::Collection::STUB, dir)
      out, status = Open3.capture2e(RbConfig.ruby, Gem.bin_path("rbs", "rbs"), "-r", "date", "-r", "bigdecimal", "-I", dir, "validate")
      assert status.success?, out
    end
  end

  def test_a_plain_class_is_written_as_its_files_define_it_without_what_the_app_declares
    assert_equal <<~RBS, written.fetch("shipping_quote.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::ShippingQuote
        prepend ::RoundedPrice

        RATES: untyped
        def carrier: () ?{ (?) -> untyped } -> untyped
        def initialize: (untyped parcel, ?untyped carrier, ?express: untyped) ?{ (?) -> untyped } -> void
        private def rate: (untyped zone) ?{ (?) -> untyped } -> untyped
        def self.cheapest: (untyped parcel, ?untyped carriers) ?{ (?) -> untyped } -> untyped
      end
    RBS
  end

  def test_a_data_class_takes_its_members_as_its_own_initialize_allows
    assert_equal <<~RBS, written.fetch("parcel.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::Parcel < ::Data
        def weight: () ?{ (?) -> untyped } -> untyped
        def zone: () ?{ (?) -> untyped } -> untyped
        def self.new: (untyped weight, ?untyped zone) ?{ (?) -> untyped } -> instance
                    | (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> instance
        def self.`[]`: (untyped weight, ?untyped zone) ?{ (?) -> untyped } -> instance
                     | (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> instance
        def self.members: () -> ::Array[::Symbol]
        def heavy?: () ?{ (?) -> untyped } -> untyped
        def initialize: (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> void
      end
    RBS
  end

  # A class that prepends a module says so, and a concern that a class
  # prepends runs its prepended block on that class.
  def test_a_concern_runs_its_prepended_block_on_the_class_that_prepends_it
    assert_equal "class ::ShippingQuote\n  prepend ::RoundedPrice\n", written.fetch("shipping_quote.rbs").lines[1, 2].join
    assert_equal <<~RBS, written.fetch("rounded_price.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      module ::RoundedPrice
        extend ::ActiveSupport::Concern

        def self.included: (?untyped base) ?{ () [self: singleton(::ShippingQuote)] -> untyped } -> untyped
        def self.prepended: (?untyped base) ?{ () [self: singleton(::ShippingQuote)] -> untyped } -> untyped
      end
    RBS
  end

  def test_a_shared_api_concern_runs_on_each_api_class
    concern = Shop.facts.namespace("Labelled").with(name: "Defaults", self_type: "Grape::API", defined_methods: [])
    hosts = %w[BooksApi MapsApi].map do |name|
      Shop.facts.namespace("ShippingQuote").with(name: name, superclass: "Grape::API", includes: ["Defaults"], prepends: [])
    end
    app = Shop.app_signatures.merge("sig/grape.rbs" => "module Grape\n  class API\n  end\nend\n")
    write = lambda do |classes|
      facts = Shop.facts.with(namespaces: Shop.facts.namespaces + [concern, *classes])
      written_with(app, facts: facts).fetch("defaults.rbs")
    end
    assert_includes write.call(hosts.reverse), "[self: singleton(::BooksApi) | singleton(::MapsApi)]"
    assert_includes write.call(hosts.take(1)), "[self: singleton(::BooksApi)]"
  end

  def test_a_concern_runs_its_included_block_on_the_class_that_includes_it
    assert_equal <<~RBS, written.fetch("labelled.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      module ::Labelled : ::ApplicationRecord, ::Labelled::_Shared
        extend ::ActiveSupport::Concern

        def self.included: (?untyped base) ?{ () [self: singleton(::ApplicationRecord)] -> untyped } -> untyped
        def class: () -> (singleton(::ApplicationRecord) & ::Labelled::ClassMethods)
        def label: () ?{ (?) -> untyped } -> untyped
      end

      %a{implemented_by: ::Coupon, ::Customer}
      interface ::Labelled::_Shared
        def clear_id_change: () -> void
        def id?: () -> bool
        def id_before_type_cast: () -> untyped
        def id_for_database: () -> untyped
        def id_will_change!: () -> void
        def order_ids: () -> ::Array[::Order::Id]
        def order_ids=: (::Array[(::Order::Id | ::Integer | ::String)]) -> ::Array[::Order]?
        def orders=: (::Order::ActiveRecord_Associations_CollectionProxy | ::Order::ActiveRecord_Relation | ::Order::ActiveRecord_AssociationRelation | ::Array[::Order]) -> (::Order::ActiveRecord_Associations_CollectionProxy | ::Order::ActiveRecord_Relation | ::Order::ActiveRecord_AssociationRelation | ::Array[::Order])?
        def restore_id!: () -> void
      end
    RBS
    assert_includes written.fetch("customer.rbs"), "  include ::Labelled\n  extend ::Labelled::ClassMethods\n"
  end

  def test_a_method_run_on_another_object_leaves_the_record_interface_open
    given = Sigfactory::ClosedWorld.rebound("a.rb" => "Order::Printable.instance_method(:heading).bind_call(self)")
    rbs = written_with({}, written: { Sigfactory::ClosedWorld::MIXED => given.to_a.join(" ") })
    label = "%a{implemented_by: ::Order}\ninterface ::Order::_Record"
    assert_includes order, label
    refute_includes rbs.fetch("order.rbs"), label
    assert_includes rbs.fetch("order.rbs"), "interface ::Order::_Record"
    assert_includes rbs.fetch("order.rbs"), "%a{implemented_by: ::Order}\ninterface ::Order::_Unsaved"
    assert_includes rbs.fetch("labelled.rbs"), "%a{implemented_by: ::Coupon, ::Customer}"
  end

  # RBS looks for the method behind an alias in the interface alone.
  def test_an_alias_of_a_column_that_the_app_declares_stands_in_the_class
    body, record = order.split(/^(?=interface ::Order::_Record)/)
    assert_includes record, "  alias remark note\n"
    refute_includes body, "alias remark note"
    rbs = written_with(Shop.app_signatures.merge("sig/note.rbs" => "class Order\n  def note: () -> untyped\nend\n")).fetch("order.rbs")
    body, record = rbs.split(/^(?=interface ::Order::_Record)/)
    assert_includes body, "  alias remark note\n"
    refute_includes record, "alias remark note"
  end

  def test_a_superclass_generic_in_rbs_takes_untyped_parameters
    assert_includes written.fetch("payments/declined.rbs"), "class ::Payments::Declined < ::KeyError[untyped, untyped]\n"
    assert_includes written.fetch("dimensions.rbs"), "class ::Dimensions < ::Struct[untyped]\n"
    assert_equal "#{Sigfactory::Signatures::HEADER}module ::Payments\nend\n", written.fetch("payments.rbs")
  end

  # A method one of the app's own files declares is left out, and nothing
  # else is: taking the declaration away puts back that method alone.
  def test_what_the_app_declares_is_left_out_and_nothing_else
    without = written_with(Shop.app_signatures.except("sig/order.rbs", "sig/shipping_quote.rbs"))
    assert_equal ["  def summary: () ?{ (?) -> untyped } -> untyped\n"], without.fetch("order.rbs").lines - order.lines
    assert_equal [], order.lines - without.fetch("order.rbs").lines
    assert_equal ["  def price: (*untyped extras, zone: untyped, ?insured: untyped, **untyped surcharges) ?{ (?) -> untyped } -> untyped\n"],
                 without.fetch("shipping_quote.rbs").lines - written.fetch("shipping_quote.rbs").lines
    assert_equal written.keys, without.keys
  end

  # A class the app declares in full needs no file of sigfactory's.
  def test_a_class_the_app_declares_whole_gets_no_file
    refute written.key?("checkout.rbs")
    assert_includes written_with(Shop.app_signatures.except("sig/checkout.rbs")).fetch("checkout.rbs"),
                    "  def place: (untyped sku, untyped quantity, untyped price) ?{ (?) -> untyped } -> untyped\n"
  end

  def test_an_attribute_reads_one_type_and_takes_another
    # An enum reads nil for a value the database holds that it does not name.
    assert_includes order, "  %a{pure} def status: () -> (\"pending\" | \"paid\" | \"shipped\")?\n"
    assert_includes order, "  def status=: ((\"pending\" | \"paid\" | \"shipped\" | :pending | :paid | :shipped)) -> " \
                           "(\"pending\" | \"paid\" | \"shipped\" | :pending | :paid | :shipped)\n"
    assert_includes order, "  %a{pure} def placed_at: () -> ::ActiveSupport::TimeWithZone?\n"
    assert_includes order, "  %a{pure} def coupon_id: () -> ::Integer?\n"
    assert_includes order, "  def self.find: ((::Order::Id | ::Integer | ::String) id) -> ::Order\n"
  end

  # A test of a value of several models holds only where each reader is pure.
  def test_a_reader_with_no_nil_is_pure_beside_one_of_the_name_that_reads_nil
    models = Shop.facts.models.map do |model|
      next model unless model.name == "Comment"

      model.with(attributes: model.attributes.map { _1.name == "created_at" ? _1.with(null: true) : _1 })
    end
    facts = Shop.facts.with(models: models)
    ruby = "row = [Order.first!, Comment.first!].sample or raise\nrow.created_at && row.created_at.year\n"
    assert_empty Probe.check(ruby, facts: facts).map(&:to_s)
    refute_includes order, "%a{pure} def customer_id: () -> ::Customer::Id\n"
  end

  # The database holds a NOT NULL column to a value once the row is
  # written. A record from new has no row yet, so it is the model with an
  # interface where each such reader can be nil. A column that can be
  # null reads the same either way and is not in it, and so is an enum's,
  # which reads nil for a value it does not name. One with a default, such
  # as the total, is in it: the default is what a new order reads until
  # something assigns, and new takes nil from its caller.
  def test_a_record_from_new_reads_nil_where_a_saved_one_does_not
    assert_includes order, "  def customer_id: () -> ::Customer::Id\n"
    assert_includes order, <<~RBS
      %a{implemented_by: ::Order}
      interface ::Order::_Unsaved
        %a{pure} def id: () -> ::Order::Id?
        %a{pure} def customer_id: () -> ::Customer::Id?
        %a{pure} def total: () -> ::Money?
        %a{pure} def created_at: () -> ::ActiveSupport::TimeWithZone?
        %a{pure} def updated_at: () -> ::ActiveSupport::TimeWithZone?
    RBS
    assert_match(/^  def self\.new: .* -> \(::Order & ::Order::_Unsaved\)$/, order)
    assert_match(/^  def self\.find_or_initialize_by: .* -> \(::Order & ::Order::_Unsaved\)$/, order)
    assert_match(/^  def build: .* -> \(::Order & ::Order::_Unsaved\)$/, order)
  end

  # The checker gives a call on the model joined with the interface the
  # interface's method, so a method that hands the record on is declared
  # there again, or tap and increment would give a saved record. A method
  # a library declares in one piece keeps its own parameters, which Ruby's
  # run-time check asks for, and a private one is left out.
  def test_a_record_from_new_stays_unsaved_through_a_method_that_returns_it
    unsaved = order[/^interface ::Order::_Unsaved\n.*?^end\n/m]
    assert_includes unsaved, "  def tap: () { (::Order & ::Order::_Unsaved) -> void } -> (::Order & ::Order::_Unsaved)\n"
    assert_includes unsaved, "  def then: () -> ::Enumerator[::Order & ::Order::_Unsaved, untyped] | [T] () { (::Order & ::Order::_Unsaved) -> T } -> T\n"
    refute_includes unsaved, "def initialize_copy:"
    assert_match(/^  def increment: \(.*\) -> \(::Order & ::Order::_Unsaved\)$/, unsaved)
  end

  # A record's dup gives a new record with no id only through Ruby's dup
  # and Active Record's initialize_dup chain. A module of the app or of a
  # gem anywhere on either chain leaves dup as its library declares it.
  def test_dup_is_unsaved_only_through_active_records_own_chain
    chain = ["ActiveRecord::Associations", "ActiveModel::Dirty", "ActiveRecord::Core", "Kernel"]
    assert Sigfactory::Signatures.copies_unsaved?({ "dup" => ["Kernel"], "initialize_dup" => chain })
    refute Sigfactory::Signatures.copies_unsaved?({ "dup" => ["CustomDup", "Kernel"], "initialize_dup" => chain })
    refute Sigfactory::Signatures.copies_unsaved?({ "dup" => ["Kernel"], "initialize_dup" => ["PaperTrail::Copy", *chain] })
    refute Sigfactory::Signatures.copies_unsaved?({ "dup" => ["Kernel"], "initialize_dup" => ["", *chain] })
    refute Sigfactory::Signatures.copies_unsaved?({ "dup" => ["Kernel"], "initialize_dup" => ["Kernel"] })
    refute Sigfactory::Signatures.copies_unsaved?({})
  end

  # first_or_initialize gives new's record when the query finds none, and
  # first_or_create gives create's, which save may not have written, so
  # both may be unsaved. So may first_or_create!: create! raises when save
  # fails, but an after_create that raises ActiveRecord::Rollback ends the
  # save without an error, and the record stays unsaved.
  def test_first_or_initialize_and_first_or_create_may_give_an_unsaved_record
    unsaved = ->(name) { /^  def #{Regexp.escape(name)}: .*\n(?:\s+\|.*\n)*?\s+\|.* -> \(::Order & ::Order::_Unsaved\)\n/ }
    %w[self.first_or_initialize self.first_or_create self.first_or_create! first_or_initialize first_or_create].each do |name|
      assert_match unsaved.(name), order
    end
  end

  # An interface has no private member, so a private method on it would say
  # that any code may call it, which RBS::Test then asks of each new record.
  # That holds for a private method of an ancestor and for
  # one of the model's own that hides a public method of an ancestor.
  def test_the_unsaved_interface_names_no_private_method
    defs = ->(names) { names.map { |name, visibility| Sigfactory::Facts::Method.new(name:, singleton: false, visibility:, parameters: [], attribute_writer: false) } }
    owned = { "ApplicationRecord" => defs.({ "reprinted" => "public", "torn" => "private" }), "Order" => defs.({ "tap" => "private" }) }
    facts = Shop.facts.with(namespaces: Shop.facts.namespaces.map { owned.key?(_1.name) ? _1.with(defined_methods: _1.defined_methods + owned.fetch(_1.name)) : _1 })
    typed = %w[reprinted torn].map { Sigfactory::Results::Decision.new(owner: "::ApplicationRecord", name: _1, singleton: false, type: "::ApplicationRecord", reason: nil, pure: false) }
    decisions = Sigfactory::Results::Decisions.new(methods: typed, variables: [], parameters: [])
    text = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, [], decisions).fetch("order.rbs")
    unsaved = text[/^interface ::Order::_Unsaved\n.*?^end\n/m]

    assert_match(/^  def reprinted: .* -> untyped$/, unsaved)
    refute_match(/^  def (torn|tap):/, unsaved)
  end

  def test_shared_enum_methods_stand_on_what_their_bodies_call
    require "sigfactory/reflect"
    assert_equal Sigfactory::Reflect::SAVING, Sigfactory::Signatures::SAVING
    facts = Shop.facts.with(models: Shop.facts.models.map { |model| model.with(enums: model.enums.map { _1.with(shared: true) }) })
    written = lambda do |answers, late = {}, contracts = Sigfactory::Contracts.shipped|
      decisions = Sigfactory::Results::NONE.with(untyped_answers: answers)
      text = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, contracts, decisions, written: late).fetch("order.rbs")
      [text[/^  def paid\?: .*$/].strip, text[/^  def paid!: .*$/].strip]
    end
    assert_equal ["def paid?: () -> bool?", "def paid!: () -> true?"], written.call({ "==" => "bool?" })
    assert_equal "def paid?: () -> untyped", written.call({}).first
    late = { Sigfactory::Signatures.late_key("Order", "save!") => "lib/late.rake:2" }
    assert_equal "def paid!: () -> untyped", written.call({}, late).last
    assert_equal "def paid!: () -> untyped", written.call({}, {}, []).last
  end

  # Rails' predicate ends with `==` on a value that may be any object on a
  # new record, so it has what every value gives there, and no type where
  # that is not known or another method answers the name.
  def test_a_module_below_the_enum_does_not_erase_a_new_records_predicate
    method = Sigfactory::Facts::Method.new(name: "paid?", singleton: false, visibility: "public", parameters: [], attribute_writer: false)
    namespaces = Shop.facts.namespaces.map { |row| row.name == "Order::Printable" ? row.with(defined_methods: row.defined_methods + [method]) : row }
    facts = Shop.facts.with(namespaces:)
    result = Sigfactory::Results::Decision.new(owner: "::Order::Printable", name: "paid?", singleton: false, type: "::Integer", reason: nil, pure: false)
    unsaved = lambda do |rows, answers|
      decisions = Sigfactory::Results::NONE.with(methods: [result], untyped_answers: answers)
      text = Sigfactory::Signatures.of(rows, Shop.declarations, Shop.outlines, [], decisions).fetch("order.rbs")
      text[/^interface ::Order::_Unsaved\n.*?^end\n/m][/def paid\?: .*$/]
    end
    untyped = /-> untyped\z/
    assert_equal "def paid?: () -> bool?", unsaved.call(facts, { "==" => "bool?" })
    assert_match untyped, unsaved.call(facts, {})

    change = ->(**fields) { facts.with(models: facts.models.map { |model| model.name == "Order" ? model.with(**fields.transform_values { _1.call(model) }) : model }) }
    replaced = change.call(replaced: ->(model) { model.replaced.merge("paid?" => "Order::Printable") })
    assert_match untyped, unsaved.call(replaced, { "==" => "bool?" })
    bare = change.call(enums: ->(model) { model.enums.map { _1.with(instance_methods: false) } })
    assert_match untyped, unsaved.call(bare, { "==" => "bool?" })
  end

  # The checker reads a def's body as the code of a saved record, so its
  # type holds for one. A record from `new` answers the same def with
  # whatever a nil id gives, any number of calls away. The writer of a def
  # that gives nothing to read has nothing to leave out.
  def test_the_unsaved_interface_has_the_typed_defs_of_the_app_untyped
    defs = ->(rows) { rows.map { |name, parameters| Sigfactory::Facts::Method.new(name:, singleton: false, visibility: "public", parameters:, attribute_writer: false) } }
    optional = [Sigfactory::Facts::Parameter.new(kind: "opt", name: "more")]
    owned = { "Order" => defs.({ "own_plain" => optional, "stored" => [] }), "ApplicationRecord" => defs.({ "reprinted" => [], "own_plain" => [] }) }
    facts = Shop.facts.with(namespaces: Shop.facts.namespaces.map { owned.key?(_1.name) ? _1.with(defined_methods: _1.defined_methods + owned.fetch(_1.name)) : _1 })
    typed = [%w[Order own_plain ::Integer], %w[Order stored void], %w[ApplicationRecord reprinted ::Integer], %w[ApplicationRecord own_plain ::String]].map do |owner, name, type|
      Sigfactory::Results::Decision.new(owner: "::#{owner}", name:, singleton: false, type:, reason: nil, pure: false)
    end
    decisions = Sigfactory::Results::Decisions.new(methods: typed, variables: [], parameters: [])
    text = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, [], decisions).fetch("order.rbs")
    unsaved = text[/^interface ::Order::_Unsaved\n.*?^end\n/m]

    assert_includes text, "  def own_plain: (?untyped more) ?{ (?) -> untyped } -> ::Integer\n"
    assert_equal ["  def own_plain: (?untyped more) ?{ (?) -> untyped } -> untyped", "  def reprinted: () ?{ (?) -> untyped } -> untyped"],
      unsaved.lines(chomp: true).grep(/def (own_plain|stored|reprinted):/)
  end

  # The database refuses a line item whose order_id is NULL or names no
  # order, so a saved line item reads an order, and the record that may
  # not be saved reads one or nil. Assigning still takes nil. The orders
  # have no foreign key to the customers, so that reader keeps its nil.
  def test_a_belongs_to_the_database_holds_reads_its_record_once_saved
    item = written.fetch("line_item.rbs")
    assert_includes item, "  def order: () -> ::Order\n  def order=: (::Order?) -> ::Order?\n"
    assert_match(/^interface ::LineItem::_Unsaved\n(  .*def .*\n)*  %a\{pure\} def order: \(\) -> ::Order\?\n/, item)
    assert_includes order, "  %a{pure} def customer: () -> ::Customer?\n"
    refute_match(/^interface ::Order::_Unsaved\n(  .*def .*\n)*  .*def customer:/, order)
  end

  # The parent of a record can be of the record's own model, and then the
  # interface reads it unsaved. It is tested by `parent && parent.sku` all the
  # same, so the reader stays pure there.
  def test_an_association_to_the_same_model_stays_pure_on_the_unsaved_record
    shop = Shop.facts
    parented = shop.with(models: shop.models.map do |model|
      model.name == "LineItem" ? model.with(associations: model.associations + [model.associations.find { _1.name == "order" }.with(name: "parent", model: "LineItem", held: false, ids: nil)]) : model
    end)
    item = Sigfactory::Signatures.of(parented, Shop.declarations, Shop.outlines).fetch("line_item.rbs")
    assert_includes item, "  %a{pure} def parent: () -> ::LineItem?\n"
    assert_match(/^interface ::LineItem::_Unsaved\n(  .*\n)*  %a\{pure\} def parent: \(\) -> \(::LineItem & ::LineItem::_Unsaved\)\?\n/, item)
  end

  # create saves, and its block still runs before the row is written. The
  # record create! gives may be unsaved too, where an after_create raises
  # ActiveRecord::Rollback.
  def test_a_block_takes_the_record_before_its_row_is_written
    assert_match(/^  def self\.create!: .*\n +\| \(\{ .* \} attributes\) \?\{ \(::Order & ::Order::_Unsaved\) -> void \} -> \(::Order & ::Order::_Unsaved\)\n +\| \(::Hash\[::String, untyped\] attributes\) \?\{ \(::Order & ::Order::_Unsaved\) -> void \} -> \(::Order & ::Order::_Unsaved\)$/, order)
  end

  # A braced Hash literal is one positional argument to the checker, and the
  # same call as keywords to these methods: a record names the same keys.
  def test_a_braced_hash_meets_a_record_of_the_keyword_arm
    either = "(::Order::ActiveRecord_Relation | ::Order::ActiveRecord_AssociationRelation)"
    keywords = order[/^  def self\.where: .*\n +\| \((\?id: .*)\) -> #{Regexp.escape(either)}$/, 1]
    assert_includes order, "\n                | ({ #{keywords} } conditions) -> #{either}\n"
  end

  # A collection with disable_joins reads through a relation of the
  # target's own class for it, never the association relation, so its
  # queries and the target's class queries are untyped; the plain relation
  # keeps its type.
  def test_a_collection_with_disable_joins_leaves_the_target_queries_untyped
    facts = Shop.facts.then do |shop|
      shop.with(models: shop.models.map { |model| model.with(associations: model.associations.map { _1.name == "line_items" ? _1.with(disable_joins: true) : _1 }) })
    end
    line_item = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines).fetch("line_item.rbs")
    proxy = line_item[/^class ::LineItem::ActiveRecord_Associations_CollectionProxy .*?^end$/m]
    relation = line_item[/^class ::LineItem::ActiveRecord_Relation .*?^end$/m]
    assert_includes proxy, "  def none: () -> untyped\n"
    assert_includes proxy, "| (::String sql, *untyped binds) -> untyped\n"
    assert_includes line_item, "  def self.where: () -> (::Object & ::LineItem::_WhereChain)\n"
    assert_match(/^ +\| \(::String sql, \*untyped binds\) -> untyped$/, line_item[/^  def self\.where: .*?^  def /m])
    assert_includes relation, "| (::String sql, *untyped binds) -> ::LineItem::ActiveRecord_Relation\n"
    assert_includes written.fetch("line_item.rbs")[/^class ::LineItem::ActiveRecord_Associations_CollectionProxy .*?^end$/m], "| (::String sql, *untyped binds) -> ::LineItem::ActiveRecord_AssociationRelation\n"
    # The class's in_batches yields the relation in scope, which a shipped
    # contract names; with disable_joins it is another class.
    shipped = Sigfactory::Contracts.shipped
    assert_match(/^  def self\.in_batches: .*ActiveRecord_AssociationRelation/, Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, shipped).fetch("line_item.rbs"))
    assert_includes Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, shipped).fetch("line_item.rbs"),
                    "  def self.in_batches: (*untyped, **untyped) #{Sigfactory::Signatures::LIBRARY_BLOCK} -> untyped\n"
  end

  # A sentence the app withdraws takes its contract's types away, and the
  # registry's types of the same methods with them: they stand on the
  # same bodies, so the methods stay untyped, with the sentence.
  def test_a_withdrawn_contract_leaves_its_methods_untyped
    shipped = Sigfactory::Contracts.shipped
    sentence = shipped.find { _1.name.start_with?("activerecord/record_finders") }.assumed.first
    withdrawn, unknown = Sigfactory::Contracts.withdraw(shipped, [sentence])
    assert_empty unknown
    relation = ->(files) { files.fetch("order.rbs")[/^class ::Order::ActiveRecord_Relation .*?^end$/m] }
    assert_includes relation.(Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, shipped)), "  def first: () -> ::Order? | (::Integer) -> ::Array[::Order]\n"
    files = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, withdrawn)
    assert_includes relation.(files), "  def first: (*untyped, **untyped) #{Sigfactory::Signatures::LIBRARY_BLOCK} -> untyped\n"
    assert_match(/^  def self\.first: \(\*untyped, \*\*untyped\) .* -> untyped$/, files.fetch("order.rbs"))
    refute_match(/^  def (self\.)?first: \(\) -> ::Order\?/, files.fetch("order.rbs"))
    left = Sigfactory::Signatures.untyped(Shop.facts, Shop.declarations, Shop.outlines, withdrawn)
    reason = left.find { _1 == "Order::ActiveRecord_Relation" && _2.subject == "method first" }&.last&.reason
    assert_equal "sigfactory types it only on assumptions, and config/sigfactory.rb says that #{sentence.inspect} does not hold, so it stays untyped", reason
  end

  def test_a_scoped_association_runs_its_lambda_on_the_target_relation
    customer = written.fetch("customer.rbs")
    # The orders extend a module, so the macro takes a block too.
    assert_includes customer, "  def self.has_many: (:orders, ^() [self: ::Order::ActiveRecord_Relation] -> untyped, **untyped) ?{ () -> untyped } -> void\n" \
                              "                   | ...\n"
    assert_includes customer, "  def self.has_one: (:last_order, ^() [self: ::Order::ActiveRecord_Relation] -> untyped, **untyped) -> void\n"
  end

  # The generic module of the Rails signatures is named only where a
  # collection declares it.
  def test_each_model_has_a_relation_and_a_collection_proxy
    assert_includes order, "class ::Order::ActiveRecord_Relation < ::ActiveRecord::Relation\n  include ::Enumerable[::Order]\n\n"
    assert_includes order, "class ::Order::ActiveRecord_Associations_CollectionProxy < ::ActiveRecord::Associations::CollectionProxy\n"
    assert_includes collected.fetch("order.rbs"), "class ::Order::ActiveRecord_Relation < ::ActiveRecord::Relation\n" \
                                                  "  include ::Enumerable[::Order]\n" \
                                                  "  include ::ActiveRecord::Relation::Methods[::Order, ::Order::Id]\n"
    assert_includes collected.fetch("order.rbs"), "class ::Order::ActiveRecord_Associations_CollectionProxy < ::ActiveRecord::Associations::CollectionProxy\n"
  end

  def test_reflect_records_what_the_keyword_lists_leave_out
    require "sigfactory/reflect"
    assert_equal Sigfactory::Signatures::KEYWORD, Sigfactory::Reflect::KEYWORD
  end

  def test_a_class_of_single_table_inheritance_stands_on_its_parent
    assert_includes written.fetch("gift_coupon.rbs"), "class ::GiftCoupon < ::Coupon\n  def class: () -> singleton(::GiftCoupon)\n"
    assert_includes collected.fetch("gift_coupon.rbs"), "class ::GiftCoupon < ::Coupon\n" \
                                                        "  extend ::ActiveRecord::Base::ClassMethods[::GiftCoupon, (::GiftCoupon::ActiveRecord_Relation | ::GiftCoupon::ActiveRecord_AssociationRelation), ::Integer]\n"
  end

  # The shop's test folder is checked, and the autoloaders never load it,
  # so its classes come from its source.
  def test_a_class_the_autoloaders_do_not_load_is_written_from_its_source
    assert_equal <<~RBS, written.fetch("receipt_printer.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::ReceiptPrinter
        def heading: (untyped customer) ?{ (?) -> untyped } -> untyped
        def latest: (untyped order) ?{ (?) -> untyped } -> untyped
        def lines: (untyped order) ?{ (?) -> untyped } -> untyped
      end
    RBS
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::OrderTest < ::ActiveSupport::TestCase\nend\n", written.fetch("order_test.rbs")
  end

  # The Rails signatures give a test's blocks no self, so Steep would read
  # every assertion in them as a call on the class. With no collection the
  # test case is written whole, with the same three lines in it.
  def test_the_blocks_of_a_test_run_on_the_test
    blocks = <<~RBS.gsub(/^/, "  ")
      def self.test: (untyped name) ?{ () [self: instance] -> untyped } -> untyped
      def self.setup: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
      def self.teardown: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
    RBS
    assert_equal <<~RBS, collected.fetch("active_support/test_case.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::ActiveSupport::TestCase
      #{blocks.chomp}
        def regular: (?untyped name) ?{ (?) -> untyped } -> untyped
      end
    RBS
    assert_includes collected_from("class CartTest < ActiveSupport::TestCase\nend\n").fetch("active_support/test_case.rbs"),
                    "  def self.test: (untyped name) ?{ () [self: instance] -> untyped } -> untyped\n"
    whole = written.fetch("active_support/test_case.rbs")
    assert_includes whole, "class ::ActiveSupport::TestCase < ::Minitest::Test\n"
    assert_includes whole, blocks
    assert_includes whole, "  def regular: (?untyped name) ?{ (?) -> untyped } -> untyped\n"
    assert_includes written_from("class CartTest < ActiveSupport::TestCase\nend\n").fetch("active_support/test_case.rbs"), blocks
  end

  # Code that neither reopens the test case nor subclasses it runs no test
  # block, and a block method the app declares keeps the app's type. The
  # shop with a collection shows it: there the test case is the Rails
  # signatures' to declare.
  def test_the_blocks_are_left_as_they_are_where_no_test_needs_them
    refute collected_from("class Printer\nend\n").key?("active_support/test_case.rbs")
    declared = written_with({ "sig/test_case.rbs" => "class ActiveSupport::TestCase\n  def self.test: (String name) { () -> void } -> void\nend\n" },
                            outlines: Sigfactory::Outline.of("class CartTest < ActiveSupport::TestCase\nend\n"), collection: true)
    assert_equal <<~RBS, declared.fetch("active_support/test_case.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::ActiveSupport::TestCase
        def self.setup: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
        def self.teardown: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
      end
    RBS
  end

  # An integration test answers the route helpers through its session and a
  # system test through a proxy, and neither includes them, so no fact says
  # so. A test of the app's that subclasses one inherits them.
  ROUTED_TESTS = { "sig/tests.rbs" => "class ActionDispatch::IntegrationTest < ActiveSupport::TestCase\nend\nclass ActionDispatch::SystemTestCase < ActiveSupport::TestCase\nend\n" }.freeze
  ROUTED_OUTLINES = <<~RUBY
    class CheckoutTest < ActionDispatch::IntegrationTest
    end
    class BrowserTest < ActionDispatch::SystemTestCase
    end
    class CartBrowserTest < BrowserTest
    end
    class CartTest < ActiveSupport::TestCase
    end
  RUBY

  # The shop's facts, as an app answers that has loaded the system test
  # case with the bodies sigfactory checked.
  def with_system_tests
    Shop.facts.with(bodies: Shop.facts.bodies.map { _1.key.start_with?("ActionDispatch::SystemTestCase#") ? _1.with(state: "active", detail: nil) : _1 })
  end

  def test_an_integration_test_and_a_system_test_answer_the_route_helpers
    files = written_with(ROUTED_TESTS, outlines: Sigfactory::Outline.of(ROUTED_OUTLINES), facts: with_system_tests, contracts: Sigfactory::Contracts.shipped)
    helpers = "  include ::Sigfactory::RoutePathHelpers\n  include ::Sigfactory::RouteUrlHelpers\n  include ::Sigfactory::RoutePolymorphicHelpers\n  include ::Sigfactory::RouteMountedHelpers\n"
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::CheckoutTest < ::ActionDispatch::IntegrationTest\n#{helpers}end\n", files.fetch("checkout_test.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::BrowserTest < ::ActionDispatch::SystemTestCase\n#{helpers}end\n", files.fetch("browser_test.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::CartBrowserTest < ::BrowserTest\nend\n", files.fetch("cart_browser_test.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::CartTest < ::ActiveSupport::TestCase\nend\n", files.fetch("cart_test.rbs")
  end

  # A class that mixes in the integration runner, itself or through a
  # module, answers the route helpers through its session, as a request
  # spec group does; one that mixes in another module does not.
  def test_a_class_that_mixes_in_the_integration_runner_answers_the_route_helpers
    outlines = Sigfactory::Outline.of(<<~RUBY)
      module Steps
        include ActionDispatch::Integration::Runner
      end
      class CheckoutSteps < Object
        include ActionDispatch::Integration::Runner
      end
      class CartSteps < Object
        include Steps
      end
      class PlainSteps < Object
        include Comparable
      end
    RUBY
    runner = { "sig/runner.rbs" => "module ActionDispatch\n  module Integration\n    module Runner\n    end\n  end\nend\n" }
    files = written_with(runner, outlines:, contracts: Sigfactory::Contracts.shipped)
    assert_includes files.fetch("checkout_steps.rbs"), "include ::Sigfactory::RoutePathHelpers"
    assert_includes files.fetch("cart_steps.rbs"), "include ::Sigfactory::RoutePathHelpers"
    refute_includes files.fetch("plain_steps.rbs"), "RoutePathHelpers"
    files = written_with(runner, outlines:)
    refute_includes files.fetch("checkout_steps.rbs"), "RoutePathHelpers"
  end

  # Where the app holds another body of a method on the way, or none of
  # the contract, a test answers no route helper, and the reason says why.
  def test_a_test_answers_the_route_helpers_only_where_its_contract_stands
    outlines = Sigfactory::Outline.of(ROUTED_OUTLINES)
    changed = with_system_tests.then { |facts| facts.with(bodies: facts.bodies.map { _1.key == "ActionDispatch::SystemTestCase#url_helpers@0" ? _1.with(digest: "0" * 64) : _1 }) }
    files = written_with(ROUTED_TESTS, outlines:, facts: changed, contracts: Sigfactory::Contracts.shipped)
    assert_includes files.fetch("checkout_test.rbs"), "include ::Sigfactory::RoutePathHelpers"
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::BrowserTest < ::ActionDispatch::SystemTestCase\nend\n", files.fetch("browser_test.rbs")
    left = written_with(ROUTED_TESTS, outlines:, facts: changed, contracts: Sigfactory::Contracts.shipped, untyped: true)
    reason = left.find { _1 == "BrowserTest" && _2.subject == "route helpers" }&.last&.reason
    assert_equal "sigfactory gives the route helpers to a test below ActionDispatch::SystemTestCase only while " \
                 "ActionDispatch::SystemTestCase#url_helpers of actionpack is the method it checked, " \
                 "and here the app's actionpack 8.1.4.1 has a body of that method that sigfactory has not checked", reason
    files = written_with(ROUTED_TESTS, outlines:, facts: with_system_tests)
    refute_includes files.fetch("checkout_test.rbs"), "include ::Sigfactory::RoutePathHelpers"
  end

  # A declared module that a library mixes into its own class is written
  # where the signatures leave the mixin out, but not where they write it,
  # even through a module they mix in, and not where its self type might
  # not hold.
  def test_a_declared_module_the_signatures_do_not_mix_in_is_mixed_in
    base = ->(files) { written_with(files, collection: true).fetch("active_record/base.rbs") }
    mixin = "  include ::GlobalID::Identification\n"
    assert_includes base.({ "sig/gid.rbs" => "module GlobalID\n  module Identification\n  end\nend\n" }), mixin
    refute_includes base.({ "sig/gid.rbs" => "module GlobalID\n  module Identification\n  end\nend\nmodule Ids\n  include GlobalID::Identification\nend\nclass ActiveRecord::Base\n  include Ids\nend\n" }), mixin
    refute_includes base.({ "sig/gid.rbs" => "module GlobalID\n  module Identification : BasicObject\n  end\nend\n" }), mixin
  end

  # Reflect read a class the autoloaders load from Ruby itself, so its shape
  # stays, and a test that reopens it adds what the class did not have.
  def test_a_class_the_facts_hold_keeps_its_shape_and_gains_what_only_the_source_defines
    quote = written_from(<<~RUBY).fetch("shipping_quote.rbs")
      class ShippingQuote
        RETRIES = 3
        def carrier(fast) = fast
        def stub_rate(zone) = zone
      end
    RUBY
    assert_equal ["  RETRIES: untyped\n", "  def stub_rate: (untyped zone) ?{ (?) -> untyped } -> untyped\n"],
                 quote.lines - written.fetch("shipping_quote.rbs").lines
    assert_equal [], written.fetch("shipping_quote.rbs").lines - quote.lines
  end

  # A name means the innermost class or module around it that exists, as
  # Ruby looks it up, and one that no signature knows is left out.
  def test_a_written_name_means_the_innermost_class_that_exists
    files = written_from(<<~RUBY)
      module Payments
        class TestCharge < CardCharge
          include Labelled
        end
      end

      class StubQuote < Unknown::Quote
      end
    RUBY
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::Payments::TestCharge < ::Payments::CardCharge\n  include ::Labelled\nend\n",
                 files.fetch("payments/test_charge.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::StubQuote\nend\n", files.fetch("stub_quote.rbs")
    assert_equal [["StubQuote", Sigfactory::Facts::Untyped.new(
      subject: "superclass Unknown::Quote", reason: "the signatures the app reads do not declare Unknown::Quote, so sigfactory leaves it out",
      fix: "declare it in a signature file under sig/", library: nil
    )]], Sigfactory::Signatures.untyped(Shop.facts, Shop.declarations, Sigfactory::Outline.of("class StubQuote < Unknown::Quote\nend\n"))
      .select { _1.first == "StubQuote" }
  end

  # A signature of a library may declare a class of the library as a module.
  # RBS refuses a class that inherits from a module, and the checker then
  # reads nothing, so the class is written with no superclass.
  def test_a_superclass_that_a_signature_declares_as_a_module_is_left_out
    outlines = Sigfactory::Outline.of("class StubQuote < Unknown::Quote\nend\n")
    Dir.mktmpdir do |dir|
      Shop.app_signatures.merge("sig/unknown.rbs" => "module Unknown\n  module Quote\n  end\nend\n").each { Probe.write(dir, _1, _2) }
      declared = Sigfactory::Declarations.read(dir, [Shop.library])
      assert_equal "#{Sigfactory::Signatures::HEADER}class ::StubQuote\nend\n", Sigfactory::Signatures.of(Shop.facts, declared, outlines).fetch("stub_quote.rbs")
      assert_equal [["StubQuote", Sigfactory::Facts::Untyped.new(
        subject: "superclass Unknown::Quote",
        reason: "a signature the app reads declares Unknown::Quote as a module, and a class cannot inherit from a module in RBS, so sigfactory leaves it out",
        fix: nil, library: nil
      )]], Sigfactory::Signatures.untyped(Shop.facts, declared, outlines).select { _1.first == "StubQuote" }
    end
  end

  # Two files that define one method in two ways leave which one wins to
  # the order they load in, which the text does not say.
  def test_a_method_two_files_define_differently_takes_anything
    files = written_from(<<~RUBY, <<~SECOND)
      class Ledger
        def total(year) = year
        def rows = []
      end
    RUBY
      class Ledger
        private

        def total(year, month) = month
        def rows = []
      end
    SECOND
    assert_equal <<~RBS, files.fetch("ledger.rbs")
      #{Sigfactory::Signatures::HEADER.chomp}
      class ::Ledger
        def rows: () ?{ (?) -> untyped } -> untyped
        def total: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped
      end
    RBS
  end

  # Rails picks a view test's helper as ConstantLookup does: the test's
  # name with "Test" cut off, then each part dropped from the end, the
  # first that is a module; or the module `tests` names, and none where
  # `tests` names it in a way the text does not settle.
  def test_a_view_test_takes_the_helper_rails_picks
    modules = %w[Admin::MoneyHelper MoneyHelper Admin]
    known = ->(name) { modules.include?(name) || name == "Admin::Order" }
    module_named = ->(name) { modules.include?(name) }
    helper = lambda do |text|
      outline = Sigfactory::Outline.of(text).find { _1.superclass } or flunk text
      Sigfactory::Signatures.helper_under_test(outline, known, module_named)
    end
    assert_equal "Admin::MoneyHelper", helper.call("module Admin\n  class MoneyHelperTest < ActionView::TestCase\n  end\nend\n")
    assert_equal "MoneyHelper", helper.call("class MoneyHelperTest < ActionView::TestCase\nend\n")
    assert_equal "Admin", helper.call("class Admin::OrderTest < ActionView::TestCase\nend\n")
    assert_nil helper.call("class ReceiptsTest < ActionView::TestCase\nend\n")
    assert_equal "MoneyHelper", helper.call("class PricesTest < ActionView::TestCase\n  tests MoneyHelper\nend\n")
    assert_nil helper.call("class PricesTest < ActionView::TestCase\n  tests :money\nend\n")
    assert_nil helper.call("class PricesTest < ActionView::TestCase\n  tests Admin::Order\nend\n")
  end

  def test_an_empty_reference_has_no_constant_to_look_up
    reference = Sigfactory::Outline::Reference.new(path: "", nesting: ["Store"])
    assert_equal "", Sigfactory::Signatures.resolve(reference, ->(name) { flunk "looked up #{name.inspect}" })
  end

  # The facts name a model's nearest superclass that is the app's or that
  # a signature declares, so they skip a library's class that no signature
  # declares. Once the booted app described that class as one outside the
  # app, the model stands on it, as its file says: a concern the model
  # includes may be written for that class.
  def test_a_model_stands_on_a_library_class_the_booted_app_described
    shelf = Shop.facts.outside.find { _1.library.nil? }.namespace.with(name: "Ledger::Record", kind: "class", superclass: "ApplicationRecord")
    under = ->(facts) { facts.with(namespaces: facts.namespaces.map { _1.name == "Comment" ? _1.with(superclass: "Ledger::Record") : _1 }) }
    skipped = Sigfactory::Signatures.of(under.(Shop.facts), Shop.declarations, Shop.outlines)
    assert_includes skipped.fetch("comment.rbs"), "class ::Comment < ::ApplicationRecord\n"

    described = under.(Shop.facts.with(outside: Shop.facts.outside + [Sigfactory::Facts::Outside.new(library: "ledger", namespace: shelf)]))
    written = Sigfactory::Signatures.of(described, Shop.declarations, Shop.outlines)
    assert_includes written.fetch("comment.rbs"), "class ::Comment < ::Ledger::Record\n"
    assert_includes written.fetch("ledger/record.rbs"), "class ::Ledger::Record < ::ApplicationRecord\n"
  end

  def test_only_a_standard_library_warrants_a_steepfile_entry
    namespace = Shop.facts.outside.find { _1.library.nil? }.namespace
    facts = Shop.facts.with(outside: [
      Sigfactory::Facts::Outside.new(library: nil, namespace: namespace.with(name: "RemoteService")),
      Sigfactory::Facts::Outside.new(library: "net-http", namespace: namespace.with(name: "Net::HTTP"))
    ])
    assert_equal ["net-http"], Sigfactory::Signatures.standard_libraries(facts, Shop.declarations)
    reports = Sigfactory::Signatures.untyped(facts, Shop.declarations).to_h
    assert_equal "methods", reports.fetch("RemoteService").subject
    standard = reports.fetch("Net::HTTP")
    assert_equal "library net-http", standard.subject
    assert_equal %(add library "net-http" to the Steepfile's target; RBS ships its signatures), standard.fix
  end

  def test_a_mounted_helper_declared_by_the_app_is_left_to_the_app
    routes = written.fetch("_route_helpers.rbs")
    assert_includes routes, "module ::Sigfactory::RouteMountedHelpers\n  def main_app: () -> (::Sigfactory::RoutePathHelpers & ::Sigfactory::RouteUrlHelpers)\nend"
    app = { "sig/receipt_link.rbs" => "class ReceiptLink\n  def main_app: () -> ReceiptLink\nend\n" }
    routes = written_with(app).fetch("_route_helpers.rbs")
    assert_includes routes, "module ::Sigfactory::RouteMountedHelpers\nend"
    refute_includes routes, "def main_app:"
    RBS::Parser.parse_signature(routes)
  end

  # The route interfaces are shared by every class that includes them, so
  # a method of the same name on a class that does not include them takes
  # no helper from the others. Where the helpers meet the app's method, in
  # the including class or in an interface it includes, RBS would refuse
  # the two definitions, and the app's declaration wins.
  def test_a_route_helper_stays_unless_the_app_declares_it_where_the_helpers_meet_it
    unrelated = { "sig/ledger.rbs" => "class Ledger\n  def order_path: () -> Integer\n  def main_app: () -> Ledger\n  def polymorphic_url: () -> Integer\nend\n" }
    routes = written_with(unrelated).fetch("_route_helpers.rbs")
    assert_includes routes, "  def order_path: (*untyped, **untyped) -> ::String\n"
    assert_includes routes, "  def main_app: () -> (::Sigfactory::RoutePathHelpers & ::Sigfactory::RouteUrlHelpers)\n"
    assert_includes routes, "  def polymorphic_url: (untyped record_or_hash_or_array, ?untyped options) -> ::String\n"

    met = { "sig/receipt_link.rbs" => "interface _Linked\n  def order_path: () -> Integer\nend\nclass ReceiptLink\n  include _Linked\nend\n" }
    routes = written_with(met).fetch("_route_helpers.rbs")
    refute_includes routes, "def order_path:"
    assert_includes routes, "  def order_url: (*untyped, **untyped) -> ::String\n"
    RBS::Parser.parse_signature(routes)
  end

  # Keep the minimum arity when argument names and positions are dropped.
  def test_parameters_keep_required_arguments_after_a_rest
    parameter = ->(kind, name = nil) { Sigfactory::Facts::Parameter.new(kind: kind, name: name) }
    assert_equal "(*untyped, **untyped)", Sigfactory::Signatures.parameters([parameter.("rest"), parameter.("keyrest")])
    assert_equal "(*untyped items, **untyped opts)", Sigfactory::Signatures.parameters([parameter.("rest", "items"), parameter.("keyrest", "opts")])
    assert_equal "(*untyped)", Sigfactory::Signatures.parameters([parameter.("opt", "a"), parameter.("req", "b")])
    assert_equal "(untyped, *untyped)", Sigfactory::Signatures.parameters([parameter.("rest", "args"), parameter.("req", "value")])
    parts = [parameter.("req", "first"), parameter.("rest", "parts"), parameter.("req", "last"), parameter.("key", "scope")]
    assert_equal "(untyped, untyped, *untyped, ?scope: untyped)", Sigfactory::Signatures.parameters(parts)
    assert_equal "(*untyped, **untyped)", Sigfactory::Signatures.parameters([parameter.("rest", "*"), parameter.("keyrest", "**"), parameter.("block", "&")])
    assert_equal "(untyped a, **untyped)", Sigfactory::Signatures.parameters([parameter.("req", "a"), parameter.("keyreq", "not a name")])
    assert_equal "(untyped, ?untyped end)", Sigfactory::Signatures.parameters([parameter.("req"), parameter.("opt", "end")])
  end
  # Rails keeps a column's and an association's methods in modules of the
  # model's own, so the model's def of the name reaches them with super.
  # With infer_types, where the booted class says the super
  # of the def is that method, the module is declared with Rails' type.
  # A model whose record interface holds the name keeps it untyped.
  def test_a_def_that_replaces_a_generated_method_reaches_it_with_super_where_types_come_from_bodies
    defs = ->(*names) { names.map { Sigfactory::Facts::Method.new(name: _1, singleton: false, visibility: "public", parameters: [], attribute_writer: false) } }
    owned = { "LineItem" => defs.("sku", "order", "sku=", "order=", "quantity"), "Order" => defs.("note") }
    supers = { "LineItem" => { "sku" => "attribute", "sku=" => "attribute", "order" => "association", "order=" => "association" }, "Order" => { "note" => "attribute" } }
    facts = Shop.facts.with(
      models: Shop.facts.models.map { supers.key?(_1.name) ? _1.with(supers: supers.fetch(_1.name)) : _1 },
      namespaces: Shop.facts.namespaces.map { owned.key?(_1.name) ? _1.with(defined_methods: _1.defined_methods + owned.fetch(_1.name)) : _1 }
    )
    off = Sigfactory::Signatures.of(facts.with(infer_types: false), Shop.declarations, Shop.outlines)
    on = Sigfactory::Signatures.of(facts.with(infer_types: true), Shop.declarations, Shop.outlines)

    refute_match(/Generated(Attribute|Association)Methods/, off.fetch("line_item.rbs"))
    item = on.fetch("line_item.rbs")
    assert_match(/^class ::LineItem < ::ApplicationRecord\n  include ::LineItem::GeneratedAttributeMethods\n  include ::LineItem::GeneratedAssociationMethods\n/, item)
    assert_match(/^module ::LineItem::GeneratedAttributeMethods\n  (%a\{pure\} )?def sku: \(\) -> ::String\nend\n/, item)
    # A column's writer gives back the value it was handed, whatever it is,
    # so it has no type to give. An association's raises for another class.
    associated = item[/^module ::LineItem::GeneratedAssociationMethods\n.*?^end\n/m]
    assert_match(/def order: \(\) -> ::Order$/, associated)
    assert_match(/def order=: \(::Order/, associated)
    unsaved = item[/^interface ::LineItem::_Unsaved\n.*?^end\n/m]
    assert_includes unsaved, "  def sku: () -> untyped\n"
    assert_includes unsaved, "  def order: () -> untyped\n"
    # quantity has no super fact, and Order's record interface holds note.
    refute_match(/^  def quantity: \(\) -> ::Integer/, item)
    refute_match(/Generated(Attribute|Association)Methods/, on.fetch("order.rbs"))
  end

  def test_a_name_every_value_answers_alike_has_its_type_where_a_signature_gives_none
    written = <<~RBS
      class ::Order < ::ApplicationRecord
        def `==`: (untyped other) ?{ (untyped) -> untyped } -> untyped
        %a{pure} def blank?: () -> untyped
        def present?: () -> ::String
        def self.nil?: () -> untyped
        def notblank?: () -> untyped
        def == : (untyped) -> untyped
      end
    RBS

    assert_equal <<~RBS, Sigfactory::Signatures.answering(written, { "==" => "bool?", "blank?" => "bool", "present?" => "bool", "nil?" => "bool" })
      class ::Order < ::ApplicationRecord
        def `==`: (untyped other) ?{ (untyped) -> untyped } -> bool?
        %a{pure} def blank?: () -> bool
        def present?: () -> ::String
        def self.nil?: () -> bool
        def notblank?: () -> untyped
        def == : (untyped) -> untyped
      end
    RBS
    assert_equal written, Sigfactory::Signatures.answering(written, {})
  end
end
