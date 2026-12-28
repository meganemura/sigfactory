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
        checker.define_singleton_method(:switched_diagnostics) do |base, dir, loaded, switches|
          passes << Dir.glob("sig/sigfactory/*/mailers.rbs", base: dir).any?
          CheckHand.switched_diagnostics(base, dir, loaded, switches)
        end
        assert_equal 1, checker.run(root, out, StringIO.new, saved: "before"), out.string
        assert_equal [false, true], passes
        assert_match(/receipt_mailer.rb:4:.*nil/i, out.string)
        assert_equal ["receipt.rbs"], Dir.children("sig/sigfactory")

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
