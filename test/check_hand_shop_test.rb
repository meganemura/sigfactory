# frozen_string_literal: true

# A draft checks the body and its caller without changing the saved RBS.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__) unless defined?(CheckHand)

class CheckHandShopTest < Minitest::Test
  def test_template_guard_only_narrows_the_read_inside_the_branch
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app/views sig/sigfactory .sigfactory])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/parcel.rb", "class Parcel; end\n")
        path = "app/views/parcel.html.erb"
        code = "if @label\n  @label.upcase\nend\n@label.upcase\n"
        File.write(path, code)
        File.write("sig/sigfactory/parcel.rbs", <<~RBS)
          module Sigfactory
            class AnyView
              @label: String?
            end
          end
          class Parcel
          end
        RBS
        page = Sigfactory::Facts::Template.new(default_render: [], path:, handler: "erb", format: "html", owner: nil, owners: [],
                                               rendered_by: [], locals: nil, undeclared_locals: [], streamed: nil, unrendered: nil,
                                               code:, unread: nil)
        facts = Shop.facts.with(check_templates: true, templates: [page], routes: [])
        locals = { Sigfactory::Templates::ANY => ["@label"] }
        checked = CheckHand.check_project(root, root, {}, Set.new, StringIO.new, facts, locals:)
        rows = checked[4].map(&:first).select { _1.path == path }
        assert_equal [4], rows.map(&:line), rows.map(&:to_s).join("\n")
      end
    end
  end

  def test_declared_mailer_variable_is_not_inferred_again_for_the_view
    Dir.mktmpdir do |root|
      owner = "::ReceiptMailer"
      path = "app/mailers/receipt_mailer.rb"
      FileUtils.mkdir_p(File.join(root, "app/mailers"))
      FileUtils.mkdir_p(File.join(root, "sig/sigfactory"))
      File.write(File.join(root, path), <<~RUBY)
        class ReceiptMailer < ActionMailer::Base
          def receipt(order)
            @order = order
            mail(to: order.email)
          end
        end
      RUBY
      page = Sigfactory::Facts::Template.new(path: "app/views/receipt_mailer/receipt.html.erb",
                                             code: "@order.number\n", owner:, owners: [owner], default_render: [],
                                             handler: "erb", format: "html", rendered_by: nil, locals: nil,
                                             undeclared_locals: nil, streamed: nil, unrendered: nil, unread: nil)
      facts = Shop.facts.with(check_templates: true, templates: [page])
      write = Sigfactory::Results::Assignment.new(path:, owner:, line: 3, name: "@order", type: "::Order | nil",
                                                   within: "receipt", singleton: false)
      project = -> { CheckHand.mailer_writes(root, root, [path], [write], [write.with(type: "untyped")], facts, Set.new) }
      hand = File.join(root, "sig/receipt.rbs")
      File.write(hand, "class ReceiptMailer\n  @order: Order?\nend\n")
      refute project.call
      assert_empty Dir.children(File.join(root, "sig/sigfactory"))
      File.write(hand, "class ReceiptMailer\nend\n")
      project.call
      preview = Dir.glob(File.join(root, "sig/sigfactory/*/mailers.rbs")).fetch(0)
      assert_includes File.read(preview), "::Sigfactory::Views::ReceiptMailer"
    end
  end

  def test_a_draft_can_type_a_previously_untyped_mailer_write
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app/mailers sig/sigfactory sig/hand .sigfactory])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        %w[facts.json facts].each { FileUtils.cp_r(File.join(Shop.dir, ".sigfactory", _1), ".sigfactory") }
        facts = JSON.parse(File.read(".sigfactory/facts.json"))
        facts["check_templates"] = true
        File.write(".sigfactory/facts.json", JSON.generate(facts))
        File.write("app/mailers/receipt_mailer.rb", <<~RUBY)
          class ReceiptMailer
            def receipt(label)
              @label = label
              @label.upcase
            end
          end
        RUBY
        File.write("sig/sigfactory/receipt.rbs", "class ReceiptMailer\n  def receipt: (untyped) -> void\nend\n")
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/receipt.rbs", "class ReceiptMailer\n  def receipt: (String?) -> void\nend\n")
        out = StringIO.new
        # The mailer needs another pass. The extra sources only need
        # the baseline and the final draft, never the intermediate one.
        passes = []
        checker = CheckHand.dup
        checker.define_singleton_method(:switched_diagnostics) do |base, dir, loaded, claims, reviews, switches|
          passes << Dir.glob("sig/sigfactory/*/mailers.rbs", base: dir).any?
          CheckHand.switched_diagnostics(base, dir, loaded, claims, reviews, switches)
        end
        assert_equal 1, checker.run(root, out, StringIO.new, saved: "before"), out.string
        assert_equal [false, true], passes
        assert_match(/receipt_mailer.rb:4:.*nil/i, out.string)
        assert_equal ["receipt.rbs"], Dir.children("sig/sigfactory")

        # The same read after an unconditional non-null write is safe.
        File.write("sig/hand/receipt.rbs", "class ReceiptMailer\n  def receipt: (String) -> void\nend\n")
        out = StringIO.new
        err = StringIO.new
        CheckHand.run(root, out, err, saved: "before")
        assert_includes err.string, "0 new diagnostics against saved signatures"
        refute_match(/receipt_mailer.rb:4:.*nil/i, out.string)

        File.write("app/mailers/receipt_mailer.rb", "class ReceiptMailer\n  def receipt(label)\n    @label = label\n  end\nend\n")
        draft = "class ReceiptMailer\n  def receipt: (::Array[::String]?) -> void\nend\n"
        File.write("sig/hand/receipt.rbs", draft)
        err = StringIO.new
        assert_equal 3, CheckHand.run(root, StringIO.new, err, saved: "before"), err.string
        assert_includes err.string, "Not projected: ::ReceiptMailer @label"
        assert_equal draft, File.read("sig/hand/receipt.rbs")
      end
    end
  end

  def test_saved_template_calls_are_checked_against_the_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app/views sig/sigfactory sig/hand .sigfactory])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/parcel.rb", "class Parcel; def self.wrap(value) = nil; end\n")
        path = "app/views/parcel.html.erb"
        File.write(path, "<%= Parcel.wrap(1) %>\n")
        %w[facts.json facts].each { FileUtils.cp_r(File.join(Shop.dir, ".sigfactory", _1), ".sigfactory") }
        facts = JSON.parse(File.read(".sigfactory/facts.json"))
        facts["check_templates"] = true
        facts["templates"] = [{ default_render: [], path: path, handler: "erb", format: "html", owner: nil, owners: [],
                                rendered_by: [], locals: nil, undeclared_locals: [], streamed: nil, unrendered: nil,
                                code: "Parcel.wrap(1)\n", unread: nil }]
        File.write(".sigfactory/facts.json", JSON.generate(facts))
        File.write("sig/sigfactory/parcel.rbs", <<~RBS)
          module Sigfactory
            class AnyView
            end
          end
          class Parcel
            def self.wrap: (Integer) -> void
          end
        RBS
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/parcel.rbs", "class Parcel\n  def self.wrap: (String) -> void\nend\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "#{path}:1:"
      end
    end
  end

  def test_an_included_module_checks_arguments_against_its_host
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        Dir.mkdir(".sigfactory")
        %w[facts.json facts].each { FileUtils.cp_r(File.join(Shop.dir, ".sigfactory", _1), ".sigfactory") }
        source = <<~RUBY
          module Packing
            def pack
              wrap(label)
            end
          end
          class ParcelBox
            def label = nil
          end
          ParcelBox.include(Packing)
        RUBY
        File.write("app/parcel.rb", source)
        File.write("sig/sigfactory/parcel.rbs", <<~RBS)
          module Packing
            def pack: () -> void
            def wrap: (String?) -> void
          end
          class ParcelBox
            include Packing
            def label: () -> String?
          end
        RBS
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/packing.rbs", "module Packing\n  def wrap: (String) -> void\nend\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_match(/app\/parcel.rb:3:.*nil/, out.string)
        assert_equal source, File.read("app/parcel.rb")
      end
    end
  end

  def test_enum_history_drafts_allow_the_database_value_on_the_old_side
    order = Shop.facts.models.find { _1.name == "Order" }
    status = order.attributes.find { _1.name == "status" }
    model = order.with(attributes: [status.with(original: "::Integer")], replaced: {})
    draft = <<~RBS
      class Order
        def status: () -> String?
        def status_was: () -> ::String?
        def status_before_last_save: () -> ("pending" | "paid")?
        def status_change: () -> ([String?, String?] | nil)
        def saved_change_to_status: () -> [String?, (Integer | String)?]?
        def status_in_database: () -> (String | Integer)?
        def status_previous_change: () -> [(String | Integer)?, String?]?
        def status_change_to_be_saved: () -> [Object?, String?]?
        def self.status_was: () -> String?
      end
    RBS
    claims = Sigfactory::HandLines.claims("sig/order.rbs" => draft)
    check = ->(target) { CheckHand.reader_nils(".", [target], claims) }
    rows = check.call(model)
    assert_equal 4, rows.size
    %w[status_was status_before_last_save status_change saved_change_to_status].each do |name|
      assert rows.one? { _1.include?("Order##{name} (") && _1.include?("::Integer") }
    end
    assert_empty check.call(model.with(attributes: [status.with(original: nil)]))
    assert_equal 3, check.call(model.with(replaced: { "status_was" => "Other" })).size
  end

  def test_an_enum_history_literal_must_allow_the_old_values_class
    original = Struct.new(:original, :reads)
    integer = original.new("::Integer", '"ready" | "sent"')
    string = original.new("::String", '"ready" | "sent"')
    rejects = ->(source, text, pair = false) { CheckHand.excludes_original?(RBS::Parser.parse_type(text), source, pair) }

    assert rejects.call(integer, "(:ready | :sent)?")
    assert rejects.call(integer, '[("ready" | false)?, String]?', true)
    assert rejects.call(string, '("ready" | 1)?')
    assert rejects.call(string, "[:ready, String]?", true)
    refute rejects.call(integer, '(0 | "ready")?')
    refute rejects.call(string, '("r" | :ready)?')
    refute rejects.call(integer, "[0, :ready]?", true)
  end

  def test_enum_key_history_distinguishes_a_stored_code_from_a_label
    order = Shop.facts.models.find { _1.name == "Order" }
    status = order.attributes.find { _1.name == "status" }
    model = order.with(primary_key: "status", attributes: [status.with(original: "::String")], replaced: {})
    draft = <<~RBS
      class Order
        def status_was: () -> ("pending" | "paid" | "shipped")?
        def id_was: () -> ("pending" | "paid" | "shipped")?
        def status_change: () -> [("paid" | "pending")?, String?]?
        def id_in_database: () -> String?
        def status_previous_change: () -> [String?, "pending"]?
        def status_in_database: () -> ("pending" | "p")?
        def id_change: () -> [Integer?, Integer?]?
      end
    RBS
    claims = Sigfactory::HandLines.claims("sig/order.rbs" => draft)
    rows = CheckHand.reader_nils(".", [model], claims)
    assert_equal 3, rows.size
    %w[status_was id_was status_change].each do |name|
      assert rows.one? { _1.include?("Order##{name} (") && _1.include?("::String") }
    end
  end

  def test_key_readers_in_a_draft_follow_the_models_primary_key
    base = Shop.facts.models.first
    id = base.attributes.first.with(name: "id", reads: "::Integer", null: false)
    code = id.with(name: "code", reads: "::String")
    model = base.with(name: "Ticket", primary_key: "code", attributes: [id, code], replaced: {},
                      unsaved: base.unsaved.with(defined: {}))
    draft = lambda do |result, target|
      text = <<~RBS
        class Ticket
          def id: () -> #{result}
          def id_was: () -> #{result}?
          def id_in_database: () -> #{result}?
          def id_before_last_save: () -> Integer?
          def self.id: () -> Integer
        end
      RBS
      CheckHand.reader_nils(".", [target], Sigfactory::HandLines.claims("sig/key.rbs" => text))
    end
    rows = draft.call("::Integer", model)
    assert_equal 3, rows.size
    %w[id id_was id_in_database].each do |name|
      assert rows.one? { _1.include?("Ticket##{name} (") && _1.include?("primary key `code` (::String)") }
    end
    assert_empty draft.call("String", model)
    assert_empty draft.call("Object", model)
    assert_empty draft.call("Integer", model.with(primary_key: ["id", "code"]))
    assert_empty draft.call("Integer", model.with(primary_key: "id"))
    assert_equal 2, draft.call("Integer", model.with(replaced: { "id" => "Other" })).size
  end

  def test_redirected_id_preserves_the_unsaved_read_site
    path = "ticket.rb"
    callback = Sigfactory::Facts::Callback.new(chain: "validate", kind: "before", condition: nil,
                                              method: "inspect_key", path: nil, line: nil)
    place = Sigfactory::Facts::Place.new(path:, line: 2)
    base = Shop.facts.models.first
    id = base.attributes.first.with(name: "id", reads: "::Integer", null: false)
    code = id.with(name: "code", reads: "::String")
    unsaved = base.unsaved.with(callbacks: [callback], defined: { "inspect_key" => place })
    model = base.with(name: "Ticket", primary_key: "code", attributes: [id, code], replaced: {}, unsaved:)
    Dir.mktmpdir do |root|
      File.write(File.join(root, path), "class Ticket\n  def inspect_key\n    self.id\n  end\nend\n")
      check = lambda do |type, target|
        text = "class Ticket\n  def id: () -> #{type}\nend\n"
        CheckHand.reader_nils(root, [target], Sigfactory::HandLines.claims("sig/key.rbs" => text))
      end
      assert_equal 1, check.call("Integer", model.with(primary_key: "id")).size
      rows = check.call("String", model)
      assert_equal 1, rows.size
      assert_includes rows.first, "ticket.rb:3 (validate > inspect_key)"
      assert_empty check.call("String?", model)
      assert_empty check.call("String", model.with(replaced: { "id" => "Other" }))
      assert_empty check.call("String", model.with(unsaved: unsaved.with(callbacks: [])))
    end
  end

  def test_handwritten_readers_can_hide_nil_in_callbacks_and_scoped_associations
    path = "appointment.rb"
    callback = Sigfactory::Facts::Callback.new(chain: "validate", kind: "before", condition: nil,
                                               method: "ordered", path: nil, line: nil)
    place = Sigfactory::Facts::Place.new(path:, line: 2)
    base = Shop.facts.models.first
    column = base.attributes.first.with(name: "starts_at", reads: "::Time", type: "datetime", null: false)
    venue = Shop.facts.models.flat_map(&:associations).find { _1.macro == "belongs_to" }
    association = venue.with(name: "venue", model: "Venue", held: false)
    unsaved = base.unsaved.with(callbacks: [callback], defined: { "ordered" => place })
    model = base.with(name: "Appointment", attributes: [column], associations: [association], unsaved:)
    hand = "class Appointment\n  def starts_at: () -> ::Time\n  def venue: () -> ::Venue\nend\n"
    Dir.mktmpdir do |root|
      File.write(File.join(root, path), <<~RUBY)
        class Appointment
          def ordered
            other.starts_at
            self.starts_at
          end
        end
      RUBY
      check = lambda do |text, target|
        CheckHand.reader_nils(root, [target], Sigfactory::HandLines.claims("sig/a.rbs" => text))
      end
      rows = check.call(hand, model)
      assert_equal 2, rows.size
      assert_includes rows.first, "sig/a.rbs:2: Appointment#starts_at removes nil before save"
      assert_includes rows.first, "appointment.rb:4 (validate > ordered)"
      refute_includes rows.first, "appointment.rb:3"
      assert_includes rows.last, "sig/a.rbs:3: Appointment#venue"
      assert_includes rows.last, "::Venue?"
      assert_empty check.call(hand.gsub("()", "(Integer)"), model)
      assert_empty check.call(hand.gsub(/(Time|Venue)$/, '\1?'), model)
      assert_empty check.call(hand, model.with(associations: [association.with(held: true)],
                                               unsaved: unsaved.with(defined: unsaved.defined.merge("starts_at" => place))))
    end
  end
end
