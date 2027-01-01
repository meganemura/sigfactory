# frozen_string_literal: true

require "test_helper"

# sigfactory owns sig/sigfactory/: it writes what the facts give, leaves a file
# that is already right untouched, and removes what the facts no longer give.
class WorkspaceTest < Minitest::Test
  def test_only_plain_enum_initializers_can_rule_out_a_new_handler
    workspace = Sigfactory::Workspace.new(Dir.tmpdir)
    model = Struct.new(:enums).new([Struct.new(:attribute, :values).new("code", ["paid"])])
    callback = Struct.new(:path, :line).new("ticket.rb", 1)
    checked = ->(text) { workspace.send(:plain_enum_initializer, callback, { callback.path => text }, model) }
    assert_equal "", checked.call("after_initialize { nil }")
    assert_equal "code=", checked.call("after_initialize { self.code = :paid }")
    assert_nil checked.call("after_initialize { self.code = :unknown }")
    assert_nil checked.call("after_initialize { self.code = install }")
    assert_nil checked.call("after_initialize { self.code = :paid }; after_initialize { install }")
    assert_nil checked.call("after_initialize { def self.method_missing(name, ...) = 52 }")
    assert_nil checked.call("after_initialize :install")
    assert_nil checked.call("after_initialize(if: -> { install }) { nil }")
    assert_nil checked.call("after_initialize(unless: :install) { self.code = :paid }")
    assert_nil checked.call("set_callback(:initialize, :after, if: :install) { nil }")
  end

  def test_nil_in_an_interface_is_explicit_only_in_the_read_for_inference
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      project = Sigfactory::Project.new(dir)
      path = "sig/box.rbs"
      signature = <<~RBS
        interface _BoxToInteger
          def to_i: () -> Integer
        end
        interface _Magnitude
          def abs: () -> Integer
        end
        interface _Nested
          include _BoxToInteger
        end
        type accepts = _Nested
        type refuses = _Magnitude
        class Box
          def initialize: (_BoxToInteger a, _BoxToInteger b, _Magnitude c, _BoxToInteger? d) -> void
          def more: (accepts a, refuses b, _Nested c) -> void
        end
      RBS
      FileUtils.mkdir_p(File.join(dir, "sig"))
      File.write(File.join(dir, path), signature)
      previous = { "sig/other.rbs" => "class Other\nend\n" }.freeze
      changed = workspace.nullable_interfaces(previous, Shop.facts, Shop.declarations, project)
      expected = signature.sub("_BoxToInteger a, _BoxToInteger b", "_BoxToInteger? a, _BoxToInteger? b")
      expected.sub!("accepts a, refuses b, _Nested c", "accepts? a, refuses b, _Nested? c")
      assert_equal previous.merge(path => expected), changed
      assert_equal signature, File.read(File.join(dir, path))
      assert_equal changed, workspace.nullable_interfaces(changed, Shop.facts, Shop.declarations, project)
    end
  end

  def test_a_constant_can_redirect_the_first_part_of_a_superclass_path
    Dir.mktmpdir do |dir|
      path = "child.rb"
      workspace = Sigfactory::Workspace.new(dir)
      key = "String#demodulize calls demodulize"
      source = <<~RUBY
        module Words
          class Base < String; end
        end
        module Box
          class Child < ActionController::Base
            def demodulize = nil
          end
        end
      RUBY
      File.write(File.join(dir, path), source)
      refute workspace.written_variables([path], Shop.facts).key?(key)

      File.write(File.join(dir, path), source.sub("module Box", "module Box; LABEL = \"ActionController\""))
      refute workspace.written_variables([path], Shop.facts).key?(key)

      # Child now inherits from Words::Base, so a String can answer nil.
      File.write(File.join(dir, path), source.sub("module Box", "module Box; ActionController = Words"))
      assert workspace.written_variables([path], Shop.facts).key?(key)
    end
  end

  def test_a_late_time_zone_namespace_changes_the_constructor_used_by_local
    Dir.mktmpdir do |dir|
      path = "app/services/alternate_zone.rb"
      FileUtils.mkdir_p(File.join(dir, "app/services"))
      workspace = Sigfactory::Workspace.new(dir)
      key = "ActiveSupport::TimeZone#local"
      File.write(File.join(dir, path), "module ActiveSupport; class TestCase; end; end")
      refute workspace.written_variables([path], Shop.facts).key?(key)
      File.write(File.join(dir, path), <<~RUBY)
        class ActiveSupport::TimeZone
          module ActiveSupport
            class TimeWithZone
              def self.new(*) = 42
            end
          end
        end
      RUBY
      assert_equal path, workspace.written_variables([path], Shop.facts).fetch(key)
    end
  end

  def test_body_signatures_reuse_only_parses_and_resolve_names_again_in_each_round
    Dir.mktmpdir do |dir|
      root = Pathname(dir)
      path = root.join("desk.rbs")
      path.write("class Label\nend\nclass Desk\n  def name: () -> Label\nend\n")
      nested = root.join("nested.rbs")
      parsed = {}
      read = lambda do
        loader = RBS::EnvironmentLoader.new(core_root: nil)
        loader.add(path: root)
        env = loader.extend(Sigfactory::Workspace::BodySignatures).environment(parsed)
        desk = env.each_rbs_source.find { _1.buffer.name == path }.declarations.last
        desk.members.first.overloads.first.method_type.type.return_type.to_s
      end
      assert_equal "::Label", read.call
      original = parsed.fetch(path)
      nested.write("class Desk::Label\nend\n")
      assert_equal "::Desk::Label", read.call
      assert_same original, parsed.fetch(path)
      time = nested.mtime
      nested.write("class Desk::Other\nend\n")
      File.utime(time, time, nested)
      assert_equal "::Label", read.call
      nested.write("class Desk::Label\nend\n")
      assert_equal "::Desk::Label", read.call
      nested.delete
      assert_equal "::Label", read.call
      path.write("class Desk\n  def name: () -> )\nend\n")
      assert_raises(RBS::ParsingError) { read.call }
    end
  end

  def test_writing_twice_changes_nothing_the_second_time
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      written = workspace.write_signatures(Shop.facts, Shop.declarations)
      assert_equal Sigfactory::Signatures.of(Shop.facts, Shop.declarations).keys.map { "sig/sigfactory/#{_1}" }, written
      assert_equal [], workspace.write_signatures(Shop.facts, Shop.declarations)
      assert_nil workspace.stale_signature(Shop.facts, Shop.declarations)
    end
  end

  # The tag builder makes an element of any name but the ones that every
  # object answers: Ruby's own, and those that a gem adds to Object. A
  # private method of Kernel answers no call with a receiver.
  def test_the_tag_builder_leaves_the_names_of_object_to_object
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "app/helpers"))
      File.write(File.join(dir, "app/helpers/a.rb"), "module A\n  def a = [tag.order_card, tag.public_send(:div), tag.tap { }, tag.presence, tag.format, tag.test]\nend\n")
      made = Sigfactory::Workspace.new(dir, contracts: []).outlines(Shop.facts, ["app/helpers/a.rb"]).find { _1.name == Sigfactory::Workspace::TAG_BUILDER } or flunk
      assert_equal %w[format order_card test], made.defined_methods.map(&:name)
      # The shipped contract gives the elements their type, so the facts of
      # the run hold their names and no outline says them again.
      shipped = Sigfactory::Workspace.new(dir)
      assert_nil shipped.outlines(Shop.facts, ["app/helpers/a.rb"]).find { _1.name == Sigfactory::Workspace::TAG_BUILDER }
      facts = shipped.with_checked(Shop.facts, ["app/helpers/a.rb"], Shop.declarations)
      assert_equal %w[format order_card test], facts.expansions.to_h.fetch("custom_tags").map { _1.fetch("accessor") }
    end
  end

  # A call such as redirect_to ends a request only as the library defines it,
  # so a file that the check leaves out counts as a checked one does. A class
  # is no controller, or that Ruby looks at after the library, the class's own
  # a module whose methods stand in the texts take nothing away.
  def test_a_halt_that_any_file_may_define_again_for_a_controller_is_replaced
    namespace = Shop.facts.namespaces.find { _1.kind == "class" } or flunk
    plain = namespace.with(includes: [], prepends: [], extends: [], defined_methods: [], gem_methods: [], superclass: nil)
    above = plain.with(name: "BasicObject")
    facts = Shop.facts.with(
      patches: [], models: [],
      namespaces: [plain.with(name: "ParcelsController", superclass: "ActionController::Metal"), plain.with(name: "Crate", superclass: "Object")],
      outside: [["Object", "BasicObject"], ["ActionController::Metal", "Object"]].map { |name, superclass| Sigfactory::Facts::Outside.new(library: "actionpack", namespace: plain.with(name:, superclass:)) } +
               [Sigfactory::Facts::Outside.new(library: nil, namespace: above.with(kind: "module"))]
    )
    replaced = ->(path, text) {
      Dir.mktmpdir do |dir|
        checked = { "app/controllers/parcels_controller.rb" => "class ParcelsController < ActionController::Metal\nend\n", "app/fold.rb" => "module Fold\nend\nActiveSupport.on_load(:active_record) { helper(Module.new { include Later }) }\n" }
        path.start_with?("app/") ? checked[path] = text : (FileUtils.mkdir_p(File.dirname(File.join(dir, path))); File.write(File.join(dir, path), text))
        Sigfactory::Workspace.new(dir).replaced_halts(checked, facts).to_a
      end
    }
    controller = ->(body) { "class ParcelsController\n  #{body}\nend\n" }
    %w[app/quiet.rb config/quiet.rb].each do |path|
      ["module Quiet\n  def redirect_to(*) = nil\nend\n", controller.("def go = define_singleton_method(:redirect_to) { nil }"), "def (Quiet.last).redirect_to(*) = nil\n",
       controller.("before_action { define_singleton_method(:redirect_to) { nil } }"), controller.("before_action { def self.redirect_to(*) = nil }"),
       "ParcelsController.class_eval 'def redirect_to(*) = nil'\n", "ParcelsController.send(:remove_method, :redirect_to)\n"].each do |text|
        assert_equal [:redirect_to], replaced.(path, text), text
      end
      [controller.("NAMES.each { |name| define_method(name) { nil } }"), "ParcelsController.prepend(Gem::Quiet)\n", "Quiet = Loud\nmodule Quiet\nend\nParcelsController.prepend(Quiet)\n"].each { assert_equal Sigfactory::Assigned::HALTS.to_a, replaced.(path, _1), _1 }
      ["class Object\n  def redirect_to(*) = nil\nend\n", "class Crate\n  def redirect_to(*) = nil\nend\n", controller.("def self.redirect_to(*) = nil"), "module Quiet\n  def fold = 1\nend\nParcelsController.prepend(Quiet)\n",
       "module Crating\n  module Quiet\n  end\n  ParcelsController.prepend(Quiet)\nend\n"].each { assert_equal [], replaced.(path, _1), _1 }
      assert_equal [:raise], replaced.(path, "class Crate\n  def raise(*) = nil\nend\n")
    end
    assert_equal [], replaced.("config/attributes.rb", "class Crate\n  attribute :code, Upcase.new\nend\n")
    assert_equal Sigfactory::Assigned::ENDS.to_a, replaced.("config/attributes.rb", "class Crate\n  attribute KINDS.first, Upcase.new\nend\n")
    assert_equal Sigfactory::Assigned::ENDS.to_a, replaced.("config/fold.rb", "class Crate\n  prepend Fold\nend\n")
    facts = facts.with(namespaces: facts.namespaces.map { _1.name == "Crate" ? _1.with(prepends: ["Fold"]) : _1 })
    assert_equal [], replaced.("config/fold.rb", "class Crate\n  prepend Fold\nend\n")
    # An initializer's module is in the facts though no gem holds it.
    late = "module Late\n  def fold = 1\nend\nCrate.prepend(Late)\n"
    fold = Sigfactory::Facts::Method.new(name: "fold", singleton: false, visibility: "public", parameters: [])
    held = above.with(name: "Late", kind: "module", superclass: nil, defined_methods: [fold])
    base = facts
    shown = ->(namespace, **others) { facts = base.with(outside: base.outside + [Sigfactory::Facts::Outside.new(library: nil, namespace:, app_methods: [fold], **others)]) }
    shown.(held)
    assert_equal [], replaced.("config/late.rb", late)
    shown.(held, library: "late")
    assert_includes replaced.("config/late.rb", late), :raise
    shown.(held.with(includes: ["Gem::Quiet"]))
    assert_includes replaced.("config/late.rb", late), :raise
    shown.(held.with(defined_methods: [fold, fold.with(name: "redirect_to")]))
    assert_includes replaced.("config/late.rb", late), :raise
    facts = base
    assert_equal [], replaced.("test/quiet_test.rb", "module Quiet\n  def redirect_to(*) = nil\nend\n")
    assert_equal [], replaced.("bin/box", "load File.join(__dir__, ARGV.first)\n")
  end

  # Ruby's default external encoding can be US-ASCII, as it is with LANG
  # unset; a label outside ASCII must still compare equal on the second run.
  # A service that is handed a Grape endpoint may lie in any folder.
  def test_any_text_of_the_app_may_write_the_params_of_an_endpoint
    input = Sigfactory::Facts::EndpointInput.new(declared: false, path: "app/api/orders_api.rb", line: 2, reason: nil, params: [])
    endpoints = Sigfactory::Facts::Endpoints.new(helpers: [], places: [], files: ["app/api/orders_api.rb"], scopes: [], inputs: [input], entities: [], answering: [])
    facts = Shop.facts.with(endpoints:)
    changed = ->(path, text) { Sigfactory::Workspace.new(Dir.tmpdir).send(:changed_params, { path => text }, {}, {}, facts) }
    late = "class Late\n  def go(api) = api.params[:id] = \"w\"\nend\n"
    %w[extras/late.rb engines/a/app/late.rb lib/late.rake db/late.rb spec/late_spec.rb].each do |path|
      assert_equal({ "Grape::Endpoint#params id" => "#{path}:2" }, changed.(path, late))
    end
    bare = "module Late\n  def go = params[:id] = \"w\"\nend\n"
    assert_equal({ "Grape::Endpoint#params id" => "extras/late.rb:2" }, changed.("extras/late.rb", bare))
    %w[app/controllers/orders_controller.rb engines/a/app/controllers/late.rb app/api/orders_api.rb spec/late_spec.rb].each { |path| assert_empty changed.(path, bare), path }
    assert_empty Sigfactory::Workspace.new(Dir.tmpdir).send(:changed_params, { "extras/late.rb" => late }, {}, {}, Shop.facts)
  end

  def test_only_a_fresh_empty_module_leaves_endpoint_params_alone
    input = Sigfactory::Facts::EndpointInput.new(declared: false, path: "app/api/orders.rb", line: 2, reason: nil, params: [])
    endpoints = Sigfactory::Facts::Endpoints.new(helpers: [], places: [], files: [], scopes: [], inputs: [input], entities: [], answering: [])
    facts = Shop.facts.with(endpoints:)
    changed = lambda do |code, extra = ""|
      texts = { "script/log.rb" => code, "lib/other.rb" => extra }
      Sigfactory::Workspace.new(Dir.tmpdir).send(:changed_params, texts, {}, {}, facts)
    end
    empty = "logger = Rails.logger; logger.extend(Module.new)"
    assert_empty changed.(empty)
    refute_empty changed.("class Log < Library; #{empty}; end")
    ["Module.new { def params = {} }", "Module.new(&body)", "Module.new, Other", "Other", "replacement"].each do |argument|
      refute_empty changed.("api.extend(#{argument})"), argument
    end
    [
      "Module = Factory", "class Module; end", "module Store::Module; end", "Object.const_set(name, Factory)",
      "def Module.new = Other", "class Class; def new = Other; end", "Module.singleton_class.define_method(:new) { Other }"
    ].each { |extra| refute_empty changed.(empty, extra), extra }
  end

  def test_a_reader_helper_can_be_called_from_another_file
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      File.write(File.join(dir, "helper.rb"), <<~RUBY)
        class ActionDispatch::Response
          def self.install(label, name)
            define_method(name) { label }
          end
        end
      RUBY
      replaced = lambda do |source|
        File.write(File.join(dir, "use.rb"), source)
        workspace.written_variables(["helper.rb", "use.rb"], Shop.facts).key?("ActionDispatch::Response#headers")
      end
      assert replaced.call("::ActionDispatch::Response.install(42, :headers)")
      assert replaced.call("ActionDispatch::Response.method(:install).call(42, :headers)")
      assert replaced.call("class ActionDispatch::Response; self.public_method(:install).to_proc[42, :headers]; end")
      refute replaced.call("Other.method(:install).call(42, :headers)")
      refute replaced.call("ActionDispatch::Response.method(:other).call(42, :headers)")
      refute replaced.call("ActionDispatch::Response.method(:install).call(:headers, :other)")
      assert replaced.call("class ActionDispatch::Response; send(*[:install, 42, :headers]); end")
      refute replaced.call("class Other; install(42, :headers); end")
      refute replaced.call("module Other; class ActionDispatch::Response; install(42, :headers); end; end")
      refute replaced.call("ActionDispatch::Response.install(:headers, :other)")
    end
  end

  def test_an_instance_method_named_by_a_helper_can_replace_a_library_reader
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      check = lambda do |owner, name|
        File.write(File.join(dir, "case.rb"), <<~RUBY)
          class #{owner}
            def self.install_reader(name)
              define_method(name) { 42 }
            end
            install_reader(:#{name})
            def request_options = { headers: {} }
          end
        RUBY
        workspace.written_variables(["case.rb"], Shop.facts).key?("ActionDispatch::Response#headers")
      end
      assert check.call("ActionDispatch::Response", "headers")
      refute check.call("Other", "headers")
      refute check.call("ActionDispatch::Response", "other")
    end
  end

  def test_an_empty_extension_does_not_override_a_library_method
    workspace = Sigfactory::Workspace.new(Dir.tmpdir)
    extensions = lambda do |text, other = ""|
      texts = { "script/log.rb" => text, "lib/extra.rb" => other }
      definitions = Sigfactory::Redefined.definitions(texts)
      workspace.send(:overriding, texts, definitions).select { _1.label == Sigfactory::Redefined::EXTENDED }
    end
    log = "logger.extend(Module.new)"
    assert_empty extensions.(log)
    assert_empty extensions.("#{log}.extend(Module.new)")
    assert_empty extensions.("controller.send(:itself).extend(Module.new)")
    assert_empty extensions.("Rails.public_send(ENV.fetch('LOG_NAME')).extend(Module.new)")
    ["extend(patch)", "extend(Module.new { def head(*) = :changed })", "send(:extend, patch)", "__send__(:extend, patch)", "public_send(:send, :extend, patch)", "try(:extend, patch)", "try!(:extend, patch)"].each do |inner|
      refute_empty extensions.("controller.#{inner}.extend(Module.new)"), inner
      refute_empty extensions.("controller.#{inner}.itself.extend(Module.new)"), inner
    end
    assert_equal 1, extensions.("#{log}; controller.extend(replacement)").size
    assert_equal 1, extensions.("controller.extend(Module.new { def head(*) = :changed })").size
    assert_equal 1, extensions.("controller.extend(Module.new(&body))").size
    assert_equal 1, extensions.(log, "def Module.new = Replacement").size
    assert_equal 1, extensions.(log, "Module = Factory").size
    assert_equal 1, extensions.("def run; #{log}; end").size
  end

  def test_a_label_outside_ascii_is_written_once
    Dir.mktmpdir do |dir|
      order = Shop.facts.model("Order") or flunk
      attributes = order.attributes.map { _1.name == "note" ? _1.with(reads: %("済み"), writes: %("済み")) : _1 }
      facts = Shop.facts.with(models: Shop.facts.models.map { _1 == order ? order.with(attributes: attributes) : _1 })
      workspace = Sigfactory::Workspace.new(dir)
      assert_includes workspace.write_signatures(facts, Shop.declarations), "sig/sigfactory/order.rbs"
      assert_equal [], workspace.write_signatures(facts, Shop.declarations)
      assert_nil workspace.stale_signature(facts, Shop.declarations)
    end
  end

  def test_response_and_controller_headers_depend_on_the_rack_constructor
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      files = %w[action_controller/metal.rbs action_dispatch/response.rbs]
      headers = lambda do |source|
        File.write(File.join(dir, "case.rb"), source)
        written = workspace.written_variables(["case.rb"], Shop.facts)
        signatures = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, [], Sigfactory::Contracts.shipped, written:)
        files.map { |file| signatures.fetch(file).lines.find { _1.include?("def headers:") }.strip }
      end
      ["", "get root_path, headers: {}", "class Other < Hash; def self.new(*) = 42; end"].each do |source|
        assert_equal ["def headers: () -> ::Rack::Headers"] * 2, headers.call(source), source
      end
      [
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{("ders")}", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{}ders", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{nil}ders", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{()}ders", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{begin end}ders", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Hea#{begin "ders" end}", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, "Head" "ers", Hash) { ActionDispatch::Response.new }',
        ':stub_const.to_proc.call(test, ActionDispatch::Response, :"Head\x65rs", Hash) { ActionDispatch::Response.new }',
        "class Rack::Headers; def self.new(*) = {}; end",
        "class ActionDispatch::Response::Headers; def self.new(*) = {}; end",
        "class ActionDispatch::Response; Headers = Hash; end",
        "ActionDispatch::Response::Headers = Hash"
      ].each do |source|
        headers.call(source).each { |signature| assert_match(/-> untyped\z/, signature, source) }
      end
    end
  end

  def test_a_removed_class_takes_its_file_with_it
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      workspace.write_signatures(Shop.facts, Shop.declarations)
      without = Shop.facts.with(models: Shop.facts.models.reject { _1.name == "GiftCoupon" },
                                namespaces: Shop.facts.namespaces.reject { _1.name == "GiftCoupon" })
      assert_equal "sig/sigfactory/gift_coupon.rbs", workspace.stale_signature(without, Shop.declarations)
      assert_equal ["sig/sigfactory/gift_coupon.rbs"], workspace.write_signatures(without, Shop.declarations)
      refute File.exist?(File.join(dir, "sig/sigfactory/gift_coupon.rbs"))
    end
  end

  # check writes the signatures too, so a file a person put there would go
  # with no word. The refusal comes before any write.
  def test_a_file_a_person_wrote_in_the_generated_folder_is_never_removed_or_replaced
    ["sig/sigfactory/mine.rbs", "sig/sigfactory/order.rbs"].each do |path|
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "sig/sigfactory"))
        File.write(File.join(dir, path), "class Mine\nend\n")
        error = assert_raises(Sigfactory::Workspace::NotOurs) { Sigfactory::Workspace.new(dir).write_signatures(Shop.facts, Shop.declarations) }
        assert_equal "#{path} was not written by sigfactory, which replaces and removes files in sig/sigfactory; " \
                     "move it to another folder under sig/, where sigfactory only reads it", error.message
        assert_equal [path], Dir.glob("sig/**/*.rbs", base: dir)
        assert_equal "class Mine\nend\n", File.read(File.join(dir, path))
      end
    end
  end

  # The text does not say whether a class the checked code defines is a
  # new one or one of a library that the code reopens, so the booted app
  # is asked about each that no library's signature declares, from the
  # top: the app's own may give a few methods of a library's class. The
  # request follows from the files alone, whatever facts were read before.
  def test_the_booted_app_is_asked_about_each_class_the_checked_code_defines
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      workspace = Sigfactory::Workspace.new(dir)
      checked = Sigfactory::Project.open(dir).checked_files
      read = -> { Sigfactory::Declarations.read(dir, Sigfactory::Project.open(dir).libraries("sig/sigfactory/x.rbs")) }
      asked = -> { workspace.unknown_references(checked, read.call) }
      opened = -> { asked.call.select { _1.path.start_with?("::") } }
      assert_equal [[]], opened.call.map(&:nesting).uniq
      assert_equal %w[::Customer ::OrderTest ::SupportNote], opened.call.map(&:path) & %w[::Customer ::OrderTest ::SupportNote]

      Probe.write(dir, "sig/order_test.rbs", "class OrderTest\nend\n")
      Probe.write(dir, "app/string_note.rb", "class String\nend\n")
      checked += ["app/string_note.rb"]
      assert_equal %w[::Customer ::OrderTest ::SupportNote], opened.call.map(&:path) & %w[::Customer ::OrderTest ::String ::SupportNote]
    end
  end

  # The shop's Steepfile checks its tests, which the autoloaders never
  # load, and its overrides, which they ignore, so sigfactory reads them from
  # source on every run, and a changed test makes its signature stale
  # without a new read of the app. Of the code they load, only a file with
  # a private constant is read, for that constant alone.
  def test_the_checked_code_the_autoloaders_do_not_load_is_read_from_its_source
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      workspace = Sigfactory::Workspace.new(dir)
      checked = Sigfactory::Project.open(dir).checked_files
      assert_equal %w[app/models/order.rb test/models/order_test.rb], checked & %w[app/models/order.rb test/models/order_test.rb]
      outlines = workspace.outlines(Shop.facts, checked)
      assert_equal %w[ActiveSupport ActiveSupport::TestCase BlankErrors DistinctMessages ErrorSummary ListSentence OrderTest ParcelLabel ReceiptFooter ReceiptPrinter ReceiptStamp SupportNote], outlines.map(&:name).sort
      label = outlines.find { _1.name == "ParcelLabel" }
      assert_equal [[], %w[PREFIX], []], [label.constants, label.private_constants, label.defined_methods]
      declared = Sigfactory::Declarations.read(dir, Shop.project(dir).libraries("sig/sigfactory/x.rbs"))
      calls = workspace.module_calls(checked)
      written = workspace.written_variables(checked, Shop.facts)
      facts = workspace.with_checked(Shop.facts, checked, declared)
      assert_nil workspace.stale_signature(facts, declared, outlines, written:, calls:)
      # The overrides mix SupportNote into two of Active Record's errors,
      # so its self is the error class they share.
      assert_equal "module ::SupportNote : ::ActiveRecord::ActiveRecordError",
                   File.read(File.join(dir, "sig/sigfactory/support_note.rbs")).lines[1].chomp

      printer = File.join(dir, "test/support/receipt_printer.rb")
      File.write(printer, File.read(printer).sub("class ReceiptPrinter\n", "class ReceiptPrinter\n  def footer = \"thanks\"\n"))
      edited = workspace.outlines(Shop.facts, checked)
      assert_equal "sig/sigfactory/receipt_printer.rbs", workspace.stale_signature(facts, declared, edited, written:, calls:)
      assert_equal ["sig/sigfactory/receipt_printer.rbs"], workspace.write_signatures(facts, declared, edited, written:, calls:)
      assert_includes File.read(File.join(dir, "sig/sigfactory/receipt_printer.rbs")), "  def footer: () ?{ (?) -> untyped } -> untyped\n"
    end
  end

  def test_a_hand_edit_is_stale_and_is_written_over
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      workspace.write_signatures(Shop.facts, Shop.declarations)
      File.write(File.join(dir, "sig/sigfactory/order.rbs"), "#{Sigfactory::Signatures::HEADER}class ::Order\nend\n")
      File.write(File.join(dir, "sig/sigfactory/stray.rbs"), "")
      assert_equal "sig/sigfactory/order.rbs", workspace.stale_signature(Shop.facts, Shop.declarations)
      assert_equal %w[sig/sigfactory/order.rbs sig/sigfactory/stray.rbs], workspace.write_signatures(Shop.facts, Shop.declarations)
      assert_nil workspace.stale_signature(Shop.facts, Shop.declarations)
    end
  end

  # The first file on which the facts and the app disagree.
  def changed_input(dir, facts = Shop.facts) = facts.inputs.reread(dir).changes_since(facts.inputs).first

  def test_the_facts_name_the_input_that_changed
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      workspace = Sigfactory::Workspace.new(dir)
      assert_nil changed_input(dir)
      File.write(File.join(dir, "app/models/refund.rb"), "class Refund < ApplicationRecord\nend\n")
      assert_equal "app/models/refund.rb", changed_input(dir)
      FileUtils.rm(File.join(dir, "app/models/refund.rb"))
      FileUtils.rm(File.join(dir, "config/sigfactory.rb"))
      assert_equal "config/sigfactory.rb", changed_input(dir)
      FileUtils.cp(File.join(Shop::DIR, "config/sigfactory.rb"), File.join(dir, "config"))
      File.write(File.join(dir, "db/schema.rb"), "\n", mode: "a")
      assert_equal "db/schema.rb", changed_input(dir)
    end
  end

  # Every file the autoloaders load is an input, and so is each file the
  # boot runs and each of the app's own signature files; sigfactory's own
  # output is not. An initializer is no autoloaded file.
  def test_the_inputs_are_the_autoloaded_files_the_boot_and_the_apps_signatures
    files = Shop.facts.inputs.files.keys
    assert_includes files, "app/services/payments/declined.rb"
    assert_includes files, "app/models/concerns/labelled.rb"
    assert_includes files, "sig/shipping_quote.rbs"
    assert_includes files, "config/initializers/errors_count.rb"
    assert_includes files, "config/environment.rb"
    assert_equal [], files.grep(%r{\Asig/sigfactory/})
    refute Shop.facts.inputs.autoloaded?("config/initializers/errors_count.rb")
    assert Shop.facts.inputs.autoloaded?("app/services/payments/declined.rb")
  end

  # A file the boot required is named by its path, so it is an input but
  # lies in no directory the app autoloads from.
  def test_a_required_file_is_an_input_and_not_autoloaded
    inputs = Sigfactory::Inputs.new(digest: "0" * 64, patterns: [*Sigfactory::Inputs::FACTS, "app/models/**/*.rb", "lib/loud.rb"], files: {}, rendering: nil)
    refute inputs.autoloaded?("lib/loud.rb")
    assert inputs.autoloaded?("app/models/order.rb")
  end

  # With no facts on disk the app is read twice, and the first read leaves out
  # what every class answers. The facts that stay are those of a full read.
  def test_the_first_facts_are_those_of_a_full_read
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, ".sigfactory/facts.json")
      full = Dir[File.join(dir, ".sigfactory/{facts.json,facts/*.json}")].to_h { [_1, File.read(_1)] }
      full.each_key { FileUtils.rm(_1) }
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      refute_nil JSON.parse(File.read(path)).fetch("core_places")
      full.each { |file, text| assert_equal text, File.read(file), File.basename(file) }
    end
  end

  # Rails loads an initializer on every boot, so a new one changes the
  # facts: sigfactory rbs reads the app again and sees what it does.
  def test_a_new_initializer_reads_the_app_again
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      workspace = Sigfactory::Workspace.new(dir)
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "lib/loud.rb"), "module Loud\n  def load(&block) = super\nend\n")
      File.write(File.join(dir, "config/initializers/loud.rb"), <<~RUBY2)
        require Rails.root.join("lib/loud").to_s
        ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.prepend(Loud) }
      RUBY2
      assert_equal "config/initializers/loud.rb", changed_input(dir)
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      facts = workspace.facts or flunk("no facts")
      assert_equal ["Loud"], facts.outside&.find { _1.namespace.name == "ActiveRecord::Relation" }&.namespace&.prepends
      assert_includes facts.inputs.files.keys, "lib/loud.rb"
      File.write(File.join(dir, "lib/loud.rb"), "\n", mode: "a")
      assert_equal "lib/loud.rb", changed_input(dir, facts)
    end
  end

  def test_removing_the_last_declaration_rechecks_a_patched_owner
    check_withdrawn_patch(referenced: true)
  end

  def test_commenting_the_last_declaration_drops_an_unreferenced_patch
    check_withdrawn_patch(referenced: false)
  end

  def check_withdrawn_patch(referenced:)
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "lib/basket.rb"), "class Basket\n  include Enumerable\n  def size = 0\nend\n")
      File.open(File.join(dir, "config/application.rb"), "a") { _1.puts "\nrequire_relative '../lib/basket'" }
      if referenced
        File.write(File.join(dir, "app/models/cart_list.rb"), "class CartList\n  def basket = Basket.new\nend\n")
      end
      File.write(File.join(dir, "config/initializers/count.rb"), 'File.write("tmp-boots", "boot\\n", mode: "a")')
      signature = File.join(dir, "sig/basket.rbs")
      read = lambda do
        status, _, err = Shop.sigfactory(dir, "untyped", "--all", "--json")
        assert_equal 0, status, err
        Sigfactory::Workspace.new(dir).facts
      end

      File.write(signature, "class Basket\n  def size: () -> Integer\nend\n")
      assert read.call.patches.any? { _1.name == "Basket" }
      boots = File.read(File.join(dir, "tmp-boots"))
      File.write(signature, "class Basket\n  def size: () -> Numeric\nend\n")
      assert read.call.patches.any? { _1.name == "Basket" }
      assert_equal boots, File.read(File.join(dir, "tmp-boots"))

      referenced ? FileUtils.rm(signature) : File.write(signature, "# withdrawn\n")
      facts = read.call
      refute facts.patches.any? { _1.name == "Basket" }
      assert_equal referenced, facts.outside.any? { _1.namespace.name == "Basket" }
    end
  end

  # No class of a library inherits from a class of the app, so a type that a
  # person writes for one in lib/ says nothing of a relation's each and size.
  # A library's own class that a file of lib/ opens does stand above it.
  def test_a_written_type_of_a_class_in_lib_leaves_the_relations_typed
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = false\n")
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "lib/basket.rb"), "class Basket\n  include Enumerable\n  def each = yield(1)\n  def size = 1\nend\n")
      File.write(File.join(dir, "app/models/cart_list.rb"), "require \"basket\"\nclass CartList\n  def basket = Basket.new\nend\n")
      File.write(File.join(dir, "sig/basket.rbs"), "class Basket\n  def each: () { (Integer) -> void } -> void\n  def size: () -> Integer\nend\n")
      typed = lambda do
        status, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        File.read(File.join(dir, "sig/sigfactory/order.rbs")).scan(/def (each|size): (.*)/).uniq
      end

      kept = typed.call
      assert Sigfactory::Workspace.new(dir).facts.patches.any? { _1.name == "Basket" }
      assert_includes kept, ["size", "() -> ::Integer"]
      refute kept.any? { |_, type| type.include?("untyped") }, kept.inspect

      File.write(File.join(dir, "lib/basket.rb"), "class ActiveRecord::Relation\n  def size = \"many\"\nend\n", mode: "a")
      assert_includes typed.call.assoc("size").last, "untyped"
    end
  end

  # A change to one of the app's signature files changes what sigfactory
  # writes, not what the app holds, so the facts stand without a boot: the
  # copy has no bin/rails to boot with.
  # The answers keep only what the signatures still ask for, as a boot
  # with them would.
  def test_a_changed_signature_file_refreshes_the_facts_without_a_boot
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      FileUtils.rm(File.join(dir, "bin/rails"))
      workspace = Sigfactory::Workspace.new(dir)
      File.write(File.join(dir, "sig/order.rbs"), "class Order\nend\n")
      assert_equal "sig/order.rbs", changed_input(dir)
      facts = workspace.fresh_facts(Sigfactory::Declarations.read(dir, []), libraries: false)
      assert_equal Shop.facts.namespaces, facts.namespaces
      assert_equal [{ "summary" => Shop.facts.answers.find { _1.name == "Order" }&.instance_methods&.fetch("summary") }, {}],
                   [Shop.facts, facts].map { |each| each.answers.find { _1.name == "Order" }&.instance_methods }
      assert_nil changed_input(dir, facts)
      File.write(File.join(dir, "app/services/shipping_quote.rb"), "\n", mode: "a")
      assert_raises(Sigfactory::Workspace::BootFailed) { workspace.fresh_facts(Sigfactory::Declarations.read(dir, []), libraries: false) }
    end
  end

  # The facts cannot say what the app answers about a name they were not
  # asked about, so a signature that names one boots the app again.
  def test_a_signature_that_names_something_new_boots_the_app
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      FileUtils.rm(File.join(dir, "bin/rails"))
      workspace = Sigfactory::Workspace.new(dir)
      File.write(File.join(dir, "sig/order.rbs"), "class Order\n  def summary: () -> String\n  def total: () -> Integer\nend\n")
      declared = Sigfactory::Declarations.read(dir, [])
      claims = declared.claims
      assert_equal ["Order#total", Sigfactory::FalseSignatures::Place.new(path: "sig/order.rbs", line: 3, column: 2)], claims.unanswered(Shop.facts.answers)
      assert_raises(Sigfactory::Workspace::BootFailed) { workspace.fresh_facts(declared, libraries: false) }
    end
  end

  # An initializer's module stands among the classes outside the app, and
  # counts as the app's where no library gave it anything.
  def test_a_module_that_an_initializer_writes
    method = Sigfactory::Facts::Method.new(name: "tell", singleton: false, visibility: "public", parameters: [])
    space = Shop.facts.namespaces.first.with(name: "Teller", kind: "module", superclass: nil, includes: [], extends: [], prepends: [], defined_methods: [method])
    names = lambda do |namespace, library: nil, app: [method]|
      row = Sigfactory::Facts::Outside.new(library:, namespace:, app_methods: app)
      Sigfactory::Workspace.new(Dir.pwd).send(:library_names, Shop.facts.with(outside: [row])).include?("Teller")
    end

    refute names.(space)
    assert names.(space, library: "teller")
    assert names.(space, app: [])
    assert names.(space.with(includes: ["Kit"]))
    assert names.(space.with(defined_methods: []), app: [])
  end
end
