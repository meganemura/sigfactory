# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/bodies"
require "sigfactory/contracts"
require "sigfactory/definitions"

# The booted shop answers for the methods of its gems that a contract
# stands on, and the contract stands or not by those answers. The
# contracts here are invented; the methods are Rails's own.
class BootedContractsTest < Minitest::Test
  C = Sigfactory::Contracts

  RELATION = "lib/active_record/relation.rb"

  # What an app or a gem can do to a library's method after the library
  # defined it.
  LOUD = <<~RUBY
    module LoudRelation
      def load(&block) = super
    end

    ActiveSupport.on_load(:active_record) do
      ActiveRecord::Relation.prepend(LoudRelation)
      ActiveRecord::Relation.class_eval { def blank? = records.blank? }
    end
  RUBY

  def premise(gem, path, key, bodies = ["0" * 64]) = C::Premise.new(gem: gem, path: path, key: key, bodies: bodies)

  def contract(name, *premises) = C::Contract.new(name: name, premises: premises, typed: [], guards: [], assumed: [])

  # A file of a gem of the shop's bundle, which is not this process's.
  def shop_file(dir, gem, path)
    out, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-rbundler/setup", "-e", "print Gem.loaded_specs.fetch(ARGV[0]).full_gem_path", gem,
                                  chdir: dir, unsetenv_others: true)
    flunk(out) unless status.success?
    File.join(out, path)
  end

  def test_the_booted_shop_answers_and_the_contracts_stand_by_its_answers
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/loud.rb", LOUD)
      declared = Sigfactory::Declarations.read(dir, [])
      save = premise("activerecord", "lib/active_record/persistence.rb", "ActiveRecord::Persistence#save@0")
      version = premise("activesupport", "lib/active_support/gem_version.rb", "ActiveSupport.gem_version@0")
      asked = [contract("saves", save, version),
               contract("loads", premise("activerecord", RELATION, "ActiveRecord::Relation#load@0"), premise("activerecord", RELATION, "ActiveRecord::Relation#blank?@0")),
               contract("folds", premise("paper", "lib/paper.rb", "Paper#fold@0"), premise("activerecord", RELATION, "ActiveRecord::Relation#fold@0"))]

      facts = Sigfactory::Workspace.new(dir, contracts: asked).fresh_facts(declared, libraries: false)
      bodies = facts.bodies or flunk("the facts hold no bodies")
      assert_equal [["ActiveRecord::Persistence#save@0", "active", nil],
                    ["ActiveRecord::Relation#blank?@0", "displaced", "defined again in config/initializers/loud.rb"],
                    ["ActiveRecord::Relation#fold@0", "unwritten", "the file has no such def"],
                    ["ActiveRecord::Relation#load@0", "displaced", "LoudRelation is prepended and answers first"],
                    ["ActiveSupport.gem_version@0", "active", nil],
                    ["Paper#fold@0", "missing", "the bundle has no such gem"]], bodies.map { [_1.key, _1.state, _1.detail] }.sort
      assert_equal [Shop.facts.rails, nil], [bodies.find { _1.key == save.key }.version, bodies.find { _1.gem == "paper" }.version]

      # The app read the file with its own Prism; sigfactory reads the
      # same body from it.
      by_key = bodies.to_h { [_1.key, _1.digest] }
      [save, version].each do |each|
        here = Sigfactory::Bodies.of(File.read(shop_file(dir, each.gem, each.path))).find { _1.key == each.key }.digest
        assert_equal here, by_key.fetch(each.key)
      end

      saves, loads, folds = C.standing(asked, bodies)
      assert_equal [["changed", by_key.fetch(save.key)], ["changed", by_key.fetch(version.key)]], saves.broken.map { [_1.state, _1.detail] }
      assert_equal %w[displaced displaced], loads.broken.map(&:state)
      assert_equal %w[missing unwritten], folds.broken.map(&:state)

      # With the bodies the app holds on the record, the contract stands,
      # and facts that answer every method asked are not read again.
      FileUtils.rm(File.join(dir, "bin/rails"))
      checked = contract("saves", save.with(bodies: [by_key.fetch(save.key)]), version.with(bodies: ["1" * 64, by_key.fetch(version.key)]))
      kept = Sigfactory::Workspace.new(dir, contracts: [checked]).fresh_facts(declared, libraries: false)
      assert_equal bodies, kept.bodies
      assert C.standing([checked], kept.bodies).first.stands?
      assert_raises(Sigfactory::Workspace::BootFailed) do
        Sigfactory::Workspace.new(dir, contracts: [contract("cuts", premise("activerecord", RELATION, "ActiveRecord::Relation#to_ary@0"))]).fresh_facts(declared, libraries: false)
      end
    end
  end

  PATHS = "lib/abstract_controller/base.rb"
  MAILER = "lib/action_mailer/base.rb"
  TYPED_PATH = "  def controller_path: () -> ::String\n"
  UNTYPED_PATH = "  def controller_path: () ?{ (untyped) -> untyped } -> untyped\n"

  # A contract on two methods a mailer of the shop answers, with the
  # bodies the shop's own gems hold: the path of a controller is a
  # String, and `mail` gives the message, a class the shop's signatures
  # do not know until the contract names it.
  def mailers(dir)
    digest = ->(gem, file, key) { Sigfactory::Bodies.of(File.read(shop_file(dir, gem, file))).find { _1.key == key }.digest }
    path = "AbstractController::Base#controller_path@0"
    mail = "ActionMailer::Base#mail@0"
    C::Contract.new(
      name: "mailers",
      premises: [premise("actionpack", PATHS, path, [digest.("actionpack", PATHS, path)]), premise("actionmailer", MAILER, mail, [digest.("actionmailer", MAILER, mail)])],
      typed: [C::Member.new(owner: "AbstractController::Base", name: "controller_path", gem: "actionpack", path: PATHS, shape: "()", type: "() -> ::String", defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil),
              C::Member.new(owner: "ActionMailer::Base", name: "mail", gem: "actionmailer", path: MAILER, shape: "(?untyped headers)",
                            type: "(?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message", defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)],
      guards: [],
      assumed: []
    )
  end

  PROBE = <<~RUBY
    class PathProbe
      def call = ReceiptMailer.new.controller_path.fold
    end
  RUBY

  def test_the_command_types_the_methods_of_a_contract_that_stands_in_the_shop
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/services/path_probe.rb", PROBE)
      contracts = [mailers(dir)]
      status, _, err = Shop.sigfactory(dir, "rbs", contracts: contracts)
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [["AbstractController::Base", "controller_path", "defined", "actionpack", PATHS, []], ["ActionMailer::Base", "mail", "defined", "actionmailer", MAILER, []]],
                   facts.typed_methods.map { [_1.owner, _1.name, _1.state, _1.gem, _1.path, _1.ahead] }
      assert_includes File.read(File.join(dir, "sig/sigfactory/abstract_controller/base.rbs")), TYPED_PATH
      assert_includes File.read(File.join(dir, "sig/sigfactory/action_mailer/base.rbs")), "  def mail: (?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message\n"
      assert_path_exists File.join(dir, "sig/sigfactory/mail/message.rbs")

      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/path_probe.rb", contracts: contracts)
      assert_equal 1, status
      assert_includes out, "app/services/path_probe.rb:2:47: [error] Type `::String` does not have method `fold`"
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      refute_match(/method (controller_path|mail):/, out)

      # The same app under a sigfactory that ships no contract.
      status, = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status
      assert_includes File.read(File.join(dir, "sig/sigfactory/abstract_controller/base.rbs")), UNTYPED_PATH
    end
  end

  # The shop loads both definitions. The wrapper returns what super gave
  # it, so using the result checks the type that wins lookup.
  def test_a_checked_wrapper_and_its_owner_both_get_the_type
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      probe = "app/controllers/orders_controller.rb"
      Probe.write(dir, probe, <<~RUBY)
        class OrdersController < ActionController::Base
          def show = redirect_to("/orders").fold
        end
      RUBY

      type = "(?untyped, ?untyped) -> ::Integer"
      premises = []
      contracts = { "Redirecting" => "(?untyped options, ?untyped response_options)", "Instrumentation" => "(*untyped)" }.map do |part, shape|
        owner = "ActionController::#{part}"
        path = "lib/action_controller/metal/#{part.downcase}.rb"
        key = "#{owner}#redirect_to@0"
        digest = Sigfactory::Bodies.of(File.read(shop_file(dir, "actionpack", path))).find { _1.key == key }.digest
        premises << premise("actionpack", path, key, [digest])
        member = C::Member.new(owner: owner, name: "redirect_to", gem: "actionpack", path: path, shape: shape,
                               type: type, defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)
        C::Contract.new(name: part, premises: premises.dup, typed: [member], guards: [], assumed: [])
      end
      status, _, err = Shop.sigfactory(dir, "rbs", contracts: contracts)
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Workspace.new(dir).facts
      ahead = facts.typed_methods.find { _1.owner == "ActionController::Redirecting" }.ahead
      assert_equal [["ActionController::Instrumentation", "module"]], ahead.map { [_1.name, _1.kind] }
      # The classes that hold the module, which the shop's own are among.
      assert_includes ahead.first.within, "OrdersController"
      contracts.each do |contract|
        file = File.join(dir, "sig/sigfactory/action_controller/#{contract.name.downcase}.rbs")
        assert_includes File.read(file), "  def redirect_to: #{type}\n"
      end
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", probe, contracts: contracts)
      assert_equal 1, status
      assert_includes out, "Type `::Integer` does not have method `fold`"
    end
  end

  # Only the booted app can see a module that no signature knows.
  # Its method runs in place of the owner's.
  def test_a_module_ahead_of_the_owner_keeps_the_method_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/loud.rb", <<~RUBY)
        module LoudPath
          def controller_path = super.upcase
        end

        ActiveSupport.on_load(:action_mailer) { prepend LoudPath }
      RUBY
      Probe.write(dir, "app/services/path_probe.rb", PROBE)
      contracts = [mailers(dir)]
      # The copy holds the shop's facts, which no file that sigfactory
      # watches has changed since: read the app again.
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [Sigfactory::Facts::Ahead.new(name: "LoudPath", kind: "module", within: %w[AbstractController::Base ActionMailer::Base ReceiptMailer])], facts.typed_methods.find { _1.name == "controller_path" }.ahead
      assert C.standing(contracts, facts.bodies).first.stands?
      assert_includes File.read(File.join(dir, "sig/sigfactory/abstract_controller/base.rbs")), UNTYPED_PATH
      assert_includes File.read(File.join(dir, "sig/sigfactory/action_mailer/base.rbs")), "-> ::Mail::Message\n"
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "AbstractController::Base method controller_path: sigfactory has a type for it, and here LoudPath answers the name ahead of AbstractController::Base, so it stays untyped\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/path_probe.rb", contracts: contracts)
      assert_equal [0, ""], [status, out.lines.grep(/path_probe/).join]
    end
  end

  # A renderer that an initializer adds under a key the first overload of
  # render takes makes that render reach the renderer, so the booted app
  # holds no value of the gate and render keeps the skeleton's type.
  def test_a_renderer_under_a_key_of_render_keeps_render_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/renderer.rb", <<~INIT)
        ActiveSupport.on_load(:action_controller) do
          ActionController.add_renderer(:html) { |value, _options| [value] }
        end
      INIT
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [], facts.expansions.fetch("plain_renders")
      render = File.read(File.join(dir, "sig/sigfactory/action_controller/instrumentation.rbs")).lines.grep(/def render:/).join
      refute_includes render, "::String"
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "ActionController::Instrumentation method render: sigfactory types a render that passes only template options and Strings, and here a renderer was added under one of those keys"
    end
  end

  # A template whose compiled method may end with another value than its
  # buffer gives render that value: a `.ruby` template gives its last
  # value, and an ERB template that returns gives what it returns. Each
  # takes the gate away, and render keeps the skeleton's type.
  def test_a_template_that_may_not_end_with_its_buffer_keeps_render_untyped
    Shop.require!(self)
    { "app/views/notes/sum.html.ruby" => "1 + 1\n", "app/views/notes/early.html.erb" => "<% return 5 %>\n",
      "app/views/notes/swap.html.erb" => "<% @output_buffer = 5 %>\n",
      "app/views/notes/named.html.erb" => "<% instance_variable_set(\"@\#{action_name}\", 5) %>\n" }.each do |path, text|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        Probe.write(dir, path, text)
        assert_equal 0, Shop.sigfactory(dir, "facts").first
        facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
        assert_equal [], facts.expansions.fetch("plain_renders"), path
      end
    end
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/views/notes/index.html.erb", "<% [1].each do |n| %><%= n %><% end %>\n")
      Probe.write(dir, "app/views/notes/feed.xml.builder", "xml.note 1\n")
      # A layout yields to the template, which a method body allows.
      Probe.write(dir, "app/views/layouts/notes.html.erb", "<%= yield %>\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [{}], facts.expansions.fetch("plain_renders")
    end
  end

  # A template ends by reading the view's buffer, so a helper it calls
  # that may write the buffer, of the app or of a gem, makes the render
  # give what it wrote, and takes both gates away.
  def test_a_helper_that_may_write_the_buffer_keeps_render_untyped
    Shop.require!(self)
    gem_helper = "module SwapGem\n  def swap = @output_buffer = [\"x\"]\nend\n"
    { "app/helpers/swap_helper.rb" => "module SwapHelper\n  def swap = @output_buffer = [\"x\"]\nend\n",
      "app/helpers/writer_helper.rb" => "module WriterHelper\n  def swap = self.output_buffer = [\"x\"]\nend\n",
      "app/helpers/text_helper.rb" => "module TextHelper\n  def swap = @output_buffer.raw_buffer.replace(\"\")\nend\n",
      "app/helpers/named_helper.rb" => "module NamedHelper\n  def swap(name) = instance_variable_set(name, [\"x\"])\nend\n",
      "app/controllers/swaps_controller.rb" => "class SwapsController < ActionController::Base\n  helper do\n    def swap = @output_buffer = [\"x\"]\n  end\nend\n",
      # A file under vendor/ stands for a gem's: moved? leaves it out.
      "vendor/swap_gem.rb" => gem_helper }.each do |path, text|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        # A controller mixes every helper of the app into its views.
        own = path.start_with?("vendor/") ? "  require Rails.root.join(\"vendor/swap_gem\")\n  helper SwapGem\n" : ""
        Probe.write(dir, "app/controllers/notes_controller.rb", "class NotesController < ActionController::Base\n#{own}end\n")
        Probe.write(dir, path, text)
        assert_equal 0, Shop.sigfactory(dir, "facts").first
        facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
        assert_equal [], facts.expansions.fetch("plain_renders"), path
        assert_empty facts.expansions.fetch("controller_renders"), path
      end
    end
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      # A helper that names the buffer only in a comment writes nothing.
      Probe.write(dir, "app/controllers/notes_controller.rb", "class NotesController < ActionController::Base\nend\n")
      Probe.write(dir, "app/helpers/shout_helper.rb", "module ShoutHelper\n  # Leaves output_buffer alone.\n  def shout(text) = text.upcase\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [{}], facts.expansions.fetch("plain_renders")
    end
  end

  # A write of the buffer inside a lambda or a def still writes the
  # template's buffer when it runs, so it takes the gate away too.
  def test_a_buffer_write_inside_a_lambda_or_a_def_keeps_render_untyped
    Shop.require!(self)
    { "app/views/notes/lam.html.erb" => "<% -> { @output_buffer = 5 }.call %>\n",
      "app/views/notes/defm.html.erb" => "<% def _x = @output_buffer = 5; _x %>\n" }.each do |path, text|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        Probe.write(dir, path, text)
        assert_equal 0, Shop.sigfactory(dir, "facts").first
        facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
        assert_equal [], facts.expansions.fetch("plain_renders"), path
      end
    end
  end

  # Where one template may end with another value, a controller whose
  # renders reach none of those templates still gets a render of its own
  # which takes a template only by the names under its prefixes; a controller that reaches it, or whose
  # subclass does, gets none.
  def test_a_controller_whose_renders_reach_only_plain_templates_gets_a_render_of_its_own
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/views/notes/early.html.erb", "<% return 5 %>\n")
      Probe.write(dir, "app/views/boxes/show.html.erb", "<%= 1 %>\n")
      Probe.write(dir, "app/views/boxes/_row.html.erb", "<%= 2 %>\n")
      Probe.write(dir, "app/views/layouts/application.html.erb", "<%= yield %>\n")
      Probe.write(dir, "app/controllers/notes_controller.rb", "class NotesController < ActionController::Base\n  def early = render(:early)\nend\n")
      Probe.write(dir, "app/controllers/boxes_controller.rb", "class BoxesController < ActionController::Base\n  def show = render(:show)\nend\n")
      Probe.write(dir, "app/controllers/crates_controller.rb", "class CratesController < ActionController::Base\nend\n")
      Probe.write(dir, "app/controllers/crates/notes_controller.rb", "module Crates\n  class NotesController < ::NotesController\n  end\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [], facts.expansions.fetch("plain_renders")
      listed = facts.expansions.fetch("controller_renders")
      assert_equal [{ "controller" => "BoxesController", "templates" => ':_row | "_row" | :show | "show"', "partials" => ':row | "row"' },
                    { "controller" => "CratesController", "templates" => "bot", "partials" => "bot" }], listed
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      boxes = File.read(File.join(dir, "sig/sigfactory/boxes_controller.rbs"))
      assert_includes boxes, 'def render: (?(:_row | "_row" | :show | "show") template, ?action: (:_row | "_row" | :show | "show"), ?partial: (:row | "row")'
      refute_includes File.read(File.join(dir, "sig/sigfactory/notes_controller.rbs")), "def render:"
      # A callback that prepends a view path may hand any file of the name
      # to every render, so no controller is listed.
      Probe.write(dir, "app/controllers/crates_controller.rb", "class CratesController < ActionController::Base\n  before_action { prepend_view_path \"themes\" }\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [], facts.expansions.fetch("controller_renders")
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      refute_includes File.read(File.join(dir, "sig/sigfactory/boxes_controller.rbs")), "def render:"
    end
  end

  # The first contract the gem ships: a controller's params. The shop has
  # no controller, so each test writes one into its copy.
  CONTROLLER = <<~RUBY
    class OrdersController < ActionController::Base
      def show = params.fetch(:id)

      def wrong = params.fecth(:id)
    end
  RUBY
  PARAMS_LINE = "ActionController::StrongParameters method params: "

  def test_the_shipped_contract_types_a_controllers_params
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/orders_controller.rb", CONTROLLER)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(File.join(dir, "sig/sigfactory/action_controller/strong_parameters.rbs")), "  def params: () -> ::ActionController::Parameters\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/orders_controller.rb")
      assert_equal 1, status
      assert_equal ["app/controllers/orders_controller.rb:4:21: [error] Type `::ActionController::Parameters` does not have method `fecth`\n"], out.lines.grep(/orders_controller/)
      _, out, = Shop.sigfactory(dir, "untyped")
      refute_includes out, PARAMS_LINE

      # A body the shipped file does not hold: the gem has not checked the
      # Action Pack of this app.
      unchecked = C.shipped.map { |contract| contract.with(premises: contract.premises.map { _1.with(bodies: ["0" * 64]) }) }
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: unchecked).first
      refute_includes File.read(File.join(dir, "sig/sigfactory/action_controller/strong_parameters.rbs")), "-> ::ActionController::Parameters"
      _, out, = Shop.sigfactory(dir, "untyped", contracts: unchecked)
      assert_includes out, "#{PARAMS_LINE}sigfactory types it only while ActionController::StrongParameters#params of actionpack is the method it checked, " \
                           "and here the app's actionpack #{Shop.facts.rails} has a body of that method that sigfactory has not checked, so it stays untyped\n" \
                           "  fix: update sigfactory; until it has checked this actionpack, the method stays untyped\n"
    end
  end

  # The shipped request: Ruby's own reader of @_request, which only Action
  # Pack writes, while no file of the app writes it.
  REQUESTS = <<~RUBY
    class ParcelsController < ActionController::Base
      def show = request.fullpath

      def wrong = request.fulpath

      def answered = response.stauts
    end
  RUBY
  REQUEST_LINE = "ActionController::Metal method request: "

  def test_the_shipped_contracts_type_a_controllers_request_and_response
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/parcels_controller.rb", REQUESTS)
      metal = File.join(dir, "sig/sigfactory/action_controller/metal.rbs")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(metal), "  def request: () -> ::ActionDispatch::Request\n"
      assert_includes File.read(metal), "  def response: () -> ::ActionDispatch::Response\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/parcels_controller.rb")
      assert_equal 1, status
      assert_equal ["app/controllers/parcels_controller.rb:4:22: [error] Type `::ActionDispatch::Request` does not have method `fulpath`\n",
                    "app/controllers/parcels_controller.rb:6:26: [error] Type `::ActionDispatch::Response` does not have method `stauts`\n"], out.lines.grep(/parcels_controller/)
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out, "ActionController::Metal#request: the controller runs inside a request that dispatch set"

      Probe.write(dir, "app/controllers/concerns/stand_in.rb", <<~RUBY)
        module StandIn
          def stand_in(request) = @_request = request
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def request: \(\) .* -> untyped$/, File.read(metal))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "#{REQUEST_LINE}sigfactory has a type for it as a reader of @_request, " \
                           "and a file of the app writes @_request (app/controllers/concerns/stand_in.rb), so it stays untyped\n"

      # set_request! is public and writes what it is given, so a call of the
      # app's takes the type away too.
      File.delete(File.join(dir, "app/controllers/concerns/stand_in.rb"))
      Probe.write(dir, "app/controllers/concerns/hand_over.rb", <<~RUBY)
        module HandOver
          def hand_over(controller, other) = controller.set_request!(other)
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def request: \(\) .* -> untyped$/, File.read(metal))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "#{REQUEST_LINE}sigfactory has a type for it as a reader of @_request, and a file of the app calls set_request! " \
                           "(app/controllers/concerns/hand_over.rb), which writes any value it is given there, so it stays untyped\n"
      # session and flash read the request, so they stand on its writers too.
      assert_includes out, "ActionController::Metal method session: sigfactory has a type for it as a method that reads @_request, and a file of the app calls set_request! " \
                           "(app/controllers/concerns/hand_over.rb), which writes any value it is given there, so it stays untyped\n"
      assert_includes out, "ActionController::Base method flash: sigfactory has a type for it as a method that reads @_request, and a file of the app calls set_request! " \
                           "(app/controllers/concerns/hand_over.rb), which writes any value it is given there, so it stays untyped\n"
      assert_includes File.read(metal), "  def session: (*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped\n"

      # response= is public and passes what it is given on to set_response!.
      Probe.write(dir, "app/controllers/concerns/answer.rb", <<~RUBY)
        module Answer
          def answer(other) = self.response = other
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def response: \(\) .* -> untyped$/, File.read(metal))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "ActionController::Metal method response: sigfactory has a type for it as a reader of @_response, and a file of the app calls response= " \
                           "(app/controllers/concerns/answer.rb), which writes any value it is given there, so it stays untyped\n"
    end
  end

  FLASH_AND_SESSION = <<~RUBY
    class CartsController < ActionController::Base
      def show
        flash[:notice] = "Saved"
        flash.now[:alert] = "Wrong"
        session[:cart_id] = 1
        session.delete(:cart_id)
      end

      def wrong = flash.nowww
    end
  RUBY
  SESSION_TYPE = "() -> (::ActionDispatch::Request::Session | ::Rack::Session::Abstract::SessionHash)"

  # The shipped flash and session of a controller, of a test that reads
  # its request's, and of a view's helper: the three answer the names in
  # the booted shop, each ahead of the next, and all have the same types.
  def test_the_shipped_contracts_type_a_controllers_flash_and_session
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/carts_controller.rb", FLASH_AND_SESSION)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      written = { "action_controller/base.rbs" => "  def flash: () -> ::ActionDispatch::Flash::FlashHash\n",
                  "action_controller/metal.rbs" => "  def session: #{SESSION_TYPE}\n",
                  "action_view/helpers/controller_helper.rbs" => "  def session: #{SESSION_TYPE}\n" }
      written.each { |path, line| assert_includes File.read(File.join(dir, "sig/sigfactory", path)), line, path }
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/carts_controller.rb")
      assert_equal 1, status
      assert_equal ["app/controllers/carts_controller.rb:9:20: [error] Type `::ActionDispatch::Flash::FlashHash` does not have method `nowww`\n"],
                   out.lines.grep(/carts_controller/)
    end
  end

  MAILBOXES = <<~RUBY
    class ApplicationMailbox < ActionMailbox::Base
      routing all: :parcels
    end
  RUBY
  PARCELS_MAILBOX = <<~RUBY
    class ParcelsMailbox < ApplicationMailbox
      def process
        mail.subject
        mail.in_reply_tooo
        inbound_email.processed?
      end
    end
  RUBY

  # The shipped mail of a mailbox, in a copy of the shop that loads Action
  # Mailbox, and the same with a file of the app that writes the mailbox's
  # inbound email.
  def test_the_shipped_contracts_type_a_mailboxs_mail
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub(%(require "action_cable/engine"\n),
                                                         %(require "action_cable/engine"\nrequire "active_storage/engine"\nrequire "action_mailbox/engine"\n)))
      Probe.write(dir, "app/mailboxes/application_mailbox.rb", MAILBOXES)
      Probe.write(dir, "app/mailboxes/parcels_mailbox.rb", PARCELS_MAILBOX)
      # A call to show used to hide the mailbox reader because an
      # unrelated controller writes a variable with the same name.
      Probe.write(dir, "app/models/order_preview.rb", <<~RUBY)
        class OrderPreview
          def render = show
          def show = "order"
        end
      RUBY
      base = File.join(dir, "sig/sigfactory/action_mailbox/base.rbs")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(base), "  def mail: () -> ::Mail::Message\n"
      assert_includes File.read(base), "  def inbound_email: () -> ::ActionMailbox::InboundEmail\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/mailboxes/parcels_mailbox.rb")
      assert_equal 1, status
      assert_equal ["app/mailboxes/parcels_mailbox.rb:4:9: [error] Type `::Mail::Message` does not have method `in_reply_tooo`\n"],
                   out.lines.grep(/parcels_mailbox/)
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out, "ActionMailbox::Base#mail: a mailbox is made by Action Mailbox, by its router or its test helper"

      Probe.write(dir, "app/mailboxes/concerns/redirected.rb", <<~RUBY)
        module Redirected
          def redirect(email) = @inbound_email = email
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def mail: \(\*untyped, \*\*untyped\) .*-> untyped$/, File.read(base))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "ActionMailbox::Base method mail: sigfactory has a type for it as a method that reads @inbound_email, " \
                           "and a file of the app writes @inbound_email (app/mailboxes/concerns/redirected.rb), so it stays untyped\n"
    end
  end

  # Rails.application is the shop's own application class, while no
  # file of the app replaces it and the object has no methods of its own.
  def test_the_shipped_contract_types_rails_application
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/app_settings.rb", <<~RUBY)
        class AppSettings
          def self.time_zone = Rails.application.confg
        end
      RUBY
      rails = File.join(dir, "sig/sigfactory/rails.rbs")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(rails), "  def self.application: () -> ::Shop::Application\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/app_settings.rb")
      assert_equal 1, status
      assert_equal ["app/models/app_settings.rb:2:41: [error] Type `::Shop::Application` does not have method `confg`\n"], out.lines.grep(/app_settings/)
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_match(/^\d+ columns of the app's tables: #{Regexp.escape(Sigfactory::Signatures::COLUMNS_PREMISE)}$/, out)
      assert_includes out, "Rails.application: The application installed at boot stays the instance of the class found in the application file."

      # The app can say that a premise does not hold, in the words of
      # sigfactory assumed; then the type that stands on it is untyped.
      config = File.join(dir, "config/sigfactory.rb")
      kept = File.read(config)
      File.write(config, kept + "Sigfactory.does_not_hold \"The application installed at boot stays the instance of the class found in the application file.\"\n")
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def self.application: \(\) .*-> untyped$/, File.read(rails))
      File.write(config, kept + "Sigfactory.does_not_hold \"the application is kept\"\n")
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [1, "sigfactory: config/sigfactory.rb:#{kept.lines.size + 1}: no type sigfactory ships assumes \"the application is kept\"; copy the sentence from sigfactory assumed\n"], [status, err]
      File.write(config, kept)
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(rails), "  def self.application: () -> ::Shop::Application\n"

      Probe.write(dir, "app/models/app_swap.rb", <<~RUBY)
        class AppSwap
          def self.swap = Shop::Application.superclass.module_parent.with(application: 7) { Rails.application }
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def self.application: \(\) .*-> untyped$/, File.read(rails))
      assert_match(/^  def self.configuration: \(\) .*-> untyped$/, File.read(rails))

      Probe.write(dir, "app/models/app_swap.rb", <<~RUBY)
        class AppSwap
          def self.swap(app) = Rails.application = app
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def self.application: \(\) .*-> untyped$/, File.read(rails))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "Rails method self.application: sigfactory has a type for it as a method that reads @application, " \
                           "and a file of the app calls application= (app/models/app_swap.rb), which writes any value it is given there, so it stays untyped\n"

      # An object with methods of its own is an instance of its singleton
      # class, which sigfactory writes in RBS alone, under the app's class.
      File.delete(File.join(dir, "app/models/app_swap.rb"))
      Probe.write(dir, "config/initializers/site.rb", <<~RUBY)
        class << Rails.application
          def domain = "shop.test"
          def name(prefix) = prefix
        end
      RUBY
      Probe.write(dir, "app/models/app_settings.rb", <<~RUBY)
        class AppSettings
          def self.time_zone = Rails.application.confg
          def self.domain = Rails.application.domain.anything
          def self.title = Rails.application.name("shop")
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(rails), "  def self.application: () -> ::Sigfactory::ApplicationObject\n"
      assert_equal <<~RBS, File.read(File.join(dir, "sig/sigfactory/_application_object.rbs"))
        # Generated by sigfactory from .sigfactory/facts.json. Do not edit: run `sigfactory rbs`.
        module Sigfactory
          class ApplicationObject < ::Shop::Application
            def domain: () ?{ (?) -> untyped } -> untyped
            def name: (untyped prefix) ?{ (?) -> untyped } -> untyped
          end
        end
      RBS
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/app_settings.rb")
      assert_equal 1, status
      assert_equal ["app/models/app_settings.rb:2:41: [error] Type `::Sigfactory::ApplicationObject` does not have method `confg`\n"], out.lines.grep(/app_settings/)
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out, "Rails.application: Sigfactory::ApplicationObject stands for the singleton class of Rails.application, which no Ruby code can name."

      # The object's own config takes the type of Rails::Application#config
      # away, and Rails.configuration, which reads it, falls with it.
      Probe.write(dir, "config/initializers/site.rb", <<~RUBY)
        class << Rails.application
          def config = super
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def self.configuration: \(\) .*-> untyped$/, File.read(rails))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "Rails method self.configuration: its type reads through `Rails::Application#config`, which stays untyped here, so it does not hold either\n"
    end
  end

  ERRORS = <<~CODE
    class OrderLabels
      def messages(order) = order.errors.full_messages

      def wrong(order) = order.errors.nope
    end
  CODE

  # The shipped errors of a model: ActiveModel::Validations answers it in
  # every model of the booted shop, and gives the record's Errors.
  def test_the_shipped_contract_types_a_models_errors
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/order_labels.rb", ERRORS)
      Probe.write(dir, "sig/order_labels.rbs", "class OrderLabels\n  def messages: (::Order) -> untyped\n  def wrong: (::Order) -> untyped\nend\n")
      # A plain class keeps @errors of its own, which no record reads.
      Probe.write(dir, "app/models/label_list.rb", "class LabelList\n  def initialize = @errors = []\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      validations = File.join(dir, "sig/sigfactory/active_model/validations.rbs")
      assert_includes File.read(validations), "  def errors: () -> ::ActiveModel::Errors\n"
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order_labels.rb")
      assert_equal 1, status
      assert_equal ["app/models/order_labels.rb:4:34: [error] Type `::ActiveModel::Errors` does not have method `nope`\n"],
                   out.lines.grep(/order_labels/)

      # A subclass that mixes the reader in puts the plain class's write on
      # an object the reader reads.
      Probe.write(dir, "app/models/checked_list.rb", "class CheckedList < LabelList\n  include ActiveModel::Validations\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def errors: \(\) .* -> untyped$/, File.read(validations))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "and a file of the app writes @errors (app/models/label_list.rb), so it stays untyped\n"
      File.delete(File.join(dir, "app/models/checked_list.rb"))

      # A module can be mixed into a model, so its write of @errors takes
      # the type away.
      Probe.write(dir, "app/models/concerns/quiet_errors.rb", "module QuietErrors\n  def quiet! = @errors = nil\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def errors: \(\) .* -> untyped$/, File.read(validations))
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "ActiveModel::Validations method errors: sigfactory has a type for it as a method that reads @errors, " \
                           "and a file of the app writes @errors (app/models/concerns/quiet_errors.rb), so it stays untyped\n"
    end
  end

  PRESENCE = <<~RUBY
    class PresenceProbe
      def present_size(name) = name.present? ? name.size : 0
      def blank_size(name) = name.blank? ? 0 : name.size
      def wrong(name) = name.size
    end
  RUBY
  PRESENCE_SIGNATURE = <<~RBS
    class PresenceProbe
      def present_size: (::String? name) -> ::Integer
      def blank_size: (::String? name) -> ::Integer
      def wrong: (::String? name) -> ::Integer
    end
  RBS

  # nil's present? gives false and its blank? true, so the checker drops
  # nil after a guard with either, until the app defines one again.
  def test_the_shipped_contracts_let_a_guard_with_present_drop_nil
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/presence_probe.rb", PRESENCE)
      Probe.write(dir, "sig/presence_probe.rbs", PRESENCE_SIGNATURE)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      nil_class = File.join(dir, "sig/sigfactory/nil_class.rbs")
      assert_includes File.read(nil_class), "  def blank?: () -> true\n  def present?: () -> false\n"
      assert_includes File.read(File.join(dir, "sig/sigfactory/true_class.rbs")), "  def blank?: () -> false\n"
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/presence_probe.rb")
      assert_equal ["app/models/presence_probe.rb:4"], out.lines.grep(/presence_probe/).map { _1[/\A[^:]+:\d+/] }

      Probe.write(dir, "config/initializers/nil_present.rb", "class NilClass\n  def present? = false\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def present\?: \(\) .*-> untyped$/, File.read(nil_class))
      assert_includes File.read(nil_class), "  def blank?: () -> true\n"
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "NilClass method present?: the app defines it on a library class, and sigfactory writes what the app defines untyped\n"
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/presence_probe.rb")
      assert_equal ["app/models/presence_probe.rb:2", "app/models/presence_probe.rb:4"], out.lines.grep(/presence_probe/).map { _1[/\A[^:]+:\d+/] }
    end
  end

  # A column write between the test of a belongs_to and its read, in the
  # model's own methods, where the checker keeps the test across a call on
  # self: a write of another column leaves the loaded target, a write of
  # its key makes the reader load it again.
  WRITES = <<~RUBY.gsub(/^(?=.)/, "  ")

      def noted
        return unless coupon
        self.note = "kept"
        coupon.code
      end

      def moved
        return unless coupon
        self.coupon_id = nil
        coupon.code
      end
  RUBY

  def test_the_shipped_contracts_let_a_write_of_another_column_keep_a_tested_belongs_to
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      order = File.join(dir, "app/models/order.rb")
      text = File.read(order)
      File.write(order, text.sub(/\nend\n\z/) { "\n#{WRITES}end\n" })
      first = text.lines.size + 2
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb")
      assert_equal ["app/models/order.rb:#{first + 8}:4: [error] Order#coupon can be nil here. " \
                    "It was checked on line #{first + 6}, but the call coupon_id= on line #{first + 7} can change it."],
                   out.lines.grep(/can be nil here/).map(&:chomp)

      # Where the writer is not the body the contract checked, any call
      # can change the record.
      Probe.write(dir, "config/initializers/loud_write.rb", <<~RUBY)
        module LoudWrite
          def _write_attribute(name, value) = super
        end

        ActiveSupport.on_load(:active_record) { ActiveRecord::AttributeMethods::Write.prepend(LoudWrite) }
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb")
      assert_equal ["app/models/order.rb:#{first + 2}", "app/models/order.rb:#{first + 8}"], out.lines.grep(/can be nil here/).map { _1[/\A[^:]+:\d+/] }
    end
  end

NOTICE_MAILER = <<~RUBY
  class NoticeMailer < ActionMailer::Base
    def notice
      mail(to: "customer@example.com", subject: "Notice").subjectt
    end
  end
RUBY

# The shipped mail of a mailer action, in a copy of the shop, and the
# same with a file of the app that calls process, which can write a
# NullMail where message reads.
def test_the_shipped_contracts_type_a_mailers_mail
  Shop.require!(self)
  Dir.mktmpdir do |dir|
    Shop.copy(dir, database: true)
    Probe.write(dir, "app/mailers/notice_mailer.rb", NOTICE_MAILER)
    base = File.join(dir, "sig/sigfactory/action_mailer/base.rbs")
    assert_equal 0, Shop.sigfactory(dir, "facts").first
    assert_equal 0, Shop.sigfactory(dir, "rbs").first
    assert_includes File.read(base), "  def mail: (?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message\n"
    assert_includes File.read(base), "  def message: () -> ::Mail::Message\n"
    status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/mailers/notice_mailer.rb")
    assert_equal 1, status
    assert_equal ["app/mailers/notice_mailer.rb:3:56: [error] Type `::Mail::Message` does not have method `subjectt`\n"],
                 out.lines.grep(/notice_mailer/)
    _, out, = Shop.sigfactory(dir, "assumed")
    assert_includes out, "ActionMailer::Base#mail: the app reads mail and message of a mailer inside its action"

    Probe.write(dir, "app/models/preview.rb", "class Preview\n  def show(mailer) = mailer.process(:notice)\nend\n")
    assert_equal 0, Shop.sigfactory(dir, "rbs").first
    assert_match(/^  def mail: \(\?untyped headers\) .*-> untyped$/, File.read(base))
    _, out, = Shop.sigfactory(dir, "untyped")
    assert_includes out, "ActionMailer::Base method mail: sigfactory has a type for it as a method that reads @_message, " \
                         "and a file of the app calls process (app/models/preview.rb), which writes any value it is given there, so it stays untyped\n"
  end
end

  def test_a_module_cannot_hide_a_params_override_by_answering_equal
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/read_hook.rb", <<~RUBY)
        module ReadHook
          def params = :foreign
          def self.equal?(other) = true
        end
        ActiveSupport.on_load(:action_controller_base) do
          prepend ReadHook
          raise unless new.params == :foreign
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(File.join(dir, "sig/sigfactory/action_controller/strong_parameters.rbs")), "def params: () ?{ (untyped) -> untyped } -> untyped"
      status, out, = Shop.sigfactory(dir, "untyped")
      assert_equal 0, status
      assert_includes out, "ReadHook answers the name ahead of ActionController::StrongParameters"
    end
  end

  def test_a_module_ahead_of_strong_parameters_keeps_params_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/orders_controller.rb", CONTROLLER)
      Probe.write(dir, "config/initializers/loud_params.rb", <<~RUBY)
        module LoudParams
          def params = super
        end

        ActiveSupport.on_load(:action_controller_base) { prepend LoudParams }
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      refute_includes File.read(File.join(dir, "sig/sigfactory/action_controller/strong_parameters.rbs")), "-> ::ActionController::Parameters"
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "#{PARAMS_LINE}sigfactory has a type for it, and here LoudParams answers the name ahead of ActionController::StrongParameters, so it stays untyped\n" \
                           "  fix: declare params on the app's class in the app's own signature files if you know its type there\n"
    end
  end

  def test_a_cached_key_can_bypass_the_default_current_attributes_lookup
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/other_context.rb", <<~RUBY)
        class OtherContext < ActiveSupport::CurrentAttributes
          @current_instances_key = :Current
          def marker = 42
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_empty facts.expansions.fetch("current_instance_keys")
    end
  end

  def test_a_current_attributes_extension_can_change_the_shared_instance_key
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      Probe.write(dir, "app/models/other_context.rb", <<~RUBY)
        class OtherContext < ActiveSupport::CurrentAttributes
          module Naming
            def name = Current.name
          end
          extend Naming
          def marker = 42
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_empty facts.expansions.fetch("current_instance_keys")
      text = File.read(File.join(dir, "sig/sigfactory/other_context.rbs"))
      assert_match(/def self\.marker: .* -> untyped$/, text)
      assert_match(/def marker: .* -> ::Integer$/, text)
    end
  end

  # The shop is asked about each method the shipped contracts stand on,
  # and about no other.
  def test_the_shops_facts_answer_for_the_shipped_contracts
    asked = C.asked(C.shipped).flat_map { |each| each.keys.map { [each.gem, each.path, _1] } }
    assert_equal asked.sort, Shop.facts.bodies.map { [_1.gem, _1.path, _1.key] }.sort
    # A member made for each value of an app is asked about once filled.
    # The shop holds no Devise, no delegated_type, no fixture file, and no
    # factory, so it fills none; its application is the one
    # Rails.application returns, whose routes give the helpers it draws,
    # and each of its models with a table fills the members Active Record
    # makes for it. Its one database names SQLite, so a migration sends on
    # to that adapter's methods, which do not include the migration's own,
    # and the count of rows a statement changed is that adapter's. It
    # draws one route, to a controller it does not have, so no params
    # holds a key as text.
    models = Shop.facts.models.map { { "model" => _1.name } }.sort_by { _1.fetch("model") }
    expansions = Shop.facts.expansions
    statements = expansions.fetch("migration_statements").map { _1.fetch("statement") }
    assert_includes statements, "add_column"
    refute_includes statements, "say"
    # A zoned time answers what Time has and it does not define: Active
    # Support's calculations and Ruby's own round, and not its own hour.
    forwarded = expansions.fetch("forwarded_time_methods").map { _1.fetch("statement") }
    assert_equal 105, forwarded.size
    assert_empty %w[monday? beginning_of_day all_day next_occurring round] - forwarded
    assert_empty %w[hour zone advance no_such_thing] & forwarded
    # A length of time hands its number what it does not define itself.
    numbers = expansions.fetch("forwarded_number_methods").map { _1.fetch("statement") }
    assert_empty %w[round floor] - numbers
    assert_empty %w[ago from_now to_i no_such_thing] & numbers
    # The tag builder makes a method for each HTML element: one that takes
    # content, and one for an element that holds none.
    elements = expansions.fetch("tag_elements").map { _1.fetch("element") }
    voids = expansions.fetch("void_tag_elements").map { _1.fetch("void") }
    assert_empty %w[div span table] - elements
    assert_empty %w[br img] - voids
    assert_empty %w[public_send content_tag_string attributes method_missing] & (elements + voids)
    assert_equal({ "application_routes" => [{ "application" => "Shop::Application", "routes" => "ActionDispatch::Routing::RouteSet" }],
                   "attachment_names" => [], "configured_application" => [], "content_sanitizer" => [], "controller_helpers" => [], "controller_renders" => [], "current_instance_keys" => [{}], "current_time" => [{}], "default_time_zone" => [{}], "delegated_types" => [], "devise_mailers" => [], "devise_mappings" => [], "factory_attributes" => [], "factory_called_back" => [], "factory_called_back_traited" => [], "factory_saved" => [], "factory_saved_traited" => [],
                   "factory_unsaved" => [], "factory_unsaved_traited" => [], "fixture_sets" => [], "models" => models, "sqlite_models" => models,
                   "migration_tables" => [{ "definition" => "ActiveRecord::ConnectionAdapters::SQLite3::TableDefinition", "table" => "ActiveRecord::ConnectionAdapters::Table" }],
                   "library_base64" => [{}], "library_digests" => [{}], "library_json" => [{}], "library_plain_text" => [], "library_rich_text" => [], "plain_lists" => [{}], "plain_strings" => [{}], "rich_texts" => [], "transliterated_strings" => [{}],
                   "mail_delivery_jobs" => [{}], "password_models" => [], "password_tokens" => [], "text_inquirer" => [{}],
                   "plain_renders" => [{}], "plain_verifiers" => [{}], "rails_application" => [{ "application" => "Shop::Application" }], "route_parameters" => [], "rails_environment" => [{}], "rails_root" => [{}], "retried_requests" => [], "token_models" => models, "unsettled_fixture_sets" => [], "whole_responses" => [{}], "zoned_times" => [{}] }, expansions.except("migration_statements", "forwarded_time_methods", "forwarded_number_methods", "tag_elements", "void_tag_elements"))
    defined, ran = Shop.facts.typed_methods.partition { !Sigfactory::Facts::RUNS.include?(_1.defined_as) }.map { |rows| rows.map { [_1.owner, _1.name] }.sort }
    assert_equal C.typed(C.expand(C.shipped, Shop.facts.expansions)).map { _1.take(2) }, defined
    assert_equal C.core(C.shipped), ran
    assert_equal Sigfactory::Facts::FORMAT, JSON.parse(File.read(File.join(Shop.dir, Sigfactory::Workspace::FACTS))).fetch("sigfactory")
  end

  # The count of rows update_all and delete_all give is the adapter's, so
  # the types are filled only where every configuration names SQLite3's
  # adapter and it answers each method on the way with Active Record's.
  def counted(dir)
    assert_equal 0, Shop.sigfactory(dir, "facts").first
    assert_equal 0, Shop.sigfactory(dir, "rbs").first
    facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
    [facts.expansions.fetch("sqlite_models"), File.read(File.join(dir, "sig/sigfactory/order.rbs"))]
  end

  def test_a_second_adapter_keeps_the_row_counts_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/database.yml"), "\nproduction:\n  adapter: postgresql\n  database: shop\n", mode: "a")
      models, order = counted(dir)
      assert_empty models
      refute_includes order, "def update_all: (untyped) -> ::Integer"
    end
  end

  # Time.zone is the default zone where a request set none, so an app that
  # boots with no default has nil there. A zone's own now is a time in it.
  def test_an_app_with_no_default_zone_keeps_the_times_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub("config.eager_load = false\n") { "#{_1}    config.time_zone = nil\n" })
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      time = File.read(File.join(dir, "sig/sigfactory/time.rbs"))
      %w[zone_default zone current].each { assert_match(/def self\.#{_1}: .* -> untyped$/, time) }
      assert_includes File.read(File.join(dir, "sig/sigfactory/active_support/time_zone.rbs")), "def now: () -> ::ActiveSupport::TimeWithZone" if File.exist?(File.join(dir, "sig/sigfactory/active_support/time_zone.rbs"))
      # The zoned time of a column is no value of Time.current, so what it
      # answers does not wait for the default zone.
      zoned = File.read(File.join(dir, ZONED))
      assert_includes zoned, "  def monday?: #{FORWARDED}\n"
      assert_includes zoned, "  def hour: () -> ::Integer\n"
      _, out, = Shop.sigfactory(dir, "untyped", "--all")
      assert_includes out, "Time method self.current: sigfactory types it by the default zone the app boots with, and here Time.zone_default holds no time zone, or a class below Time answers current itself or a text writes the zone past Time.zone=, so it stays untyped\n"
    end
  end

  ZONED = "sig/sigfactory/active_support/time_with_zone.rbs"
  FORWARDED = "(*untyped, **untyped) ?{ (*untyped, **untyped) -> untyped } -> untyped"
  # The calls a zoned time answers: Active Support's calculations and
  # Ruby's own round through method_missing, a method the app adds to Time,
  # and hour, which the class defines and a contract types.
  ZONED_CALLS = <<~RUBY
    class PickupTimes
      def slots
        now = Time.current
        [now.monday?, now.beginning_of_day, now.round(2), now.next_occurring(:monday), now.pickup_slot, now.hour,
         now.all_day.cover?(now), Order.find(1).placed_at&.end_of_month, Time.zone.now.at_beginning_of_week(:sunday)]
      end

      def wrong
        now = Time.current
        now.no_such_thing
        now.mnday?
        Order.find(1).placed_at&.beginning_of_dy
      end
    end
  RUBY

  # A zoned time answers the methods of Time that it does not define in
  # method_missing, which no def shows, so the gem declares each one, and
  # a name that neither has is still refused.
  def test_a_zoned_time_answers_the_methods_of_time
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/pickup_slot.rb", "class Time\n  def pickup_slot = hour / 4\nend\n")
      Probe.write(dir, "app/services/pickup_times.rb", ZONED_CALLS)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/pickup_times.rb")
      assert_equal 1, status
      assert_equal Shop.review(<<~TEXT), out
        app/services/pickup_times.rb:10:8: [error] Type `::ActiveSupport::TimeWithZone` does not have method `no_such_thing`
        app/services/pickup_times.rb:11:8: [error] Type `::ActiveSupport::TimeWithZone` does not have method `mnday?`
        app/services/pickup_times.rb:12:4: [error] Type `::ActiveSupport::TimeWithZone` does not have method `beginning_of_dy`
      TEXT
    end
  end

  def test_a_module_ahead_of_the_adapters_count_keeps_the_row_counts_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/loud_counts.rb", <<~RUBY)
        module LoudCounts
          def affected_rows(result) = super
        end

        ActiveSupport.on_load(:active_record_sqlite3adapter) { prepend LoudCounts }
      RUBY
      models, order = counted(dir)
      assert_empty models
      refute_includes order, "def self.delete_all: () -> ::Integer"
    end
  end

  METAL = "lib/action_controller/metal.rb"
  HEADERS = %(delegate :headers, to: "@_response")

  # A contract on a method that a `delegate` line of Action Pack defines:
  # the booted shop answers that line, and the type stands while the
  # method is the one that line makes.
  def headers(dir, shape)
    source = File.read(shop_file(dir, "actionpack", METAL))
    result = Prism.parse(source)
    line = source.lines.index { _1.strip == HEADERS } or flunk("metal.rb has no #{HEADERS} line")
    node = Sigfactory::Definitions.statement_at(result.value, line + 1) or flunk("no statement on the line")
    path = "AbstractController::Base#controller_path@0"
    body = Sigfactory::Bodies.of(File.read(shop_file(dir, "actionpack", PATHS))).find { _1.key == path }.digest
    C::Contract.new(name: "headers", premises: [premise("actionpack", PATHS, path, [body])],
                    typed: [C::Member.new(owner: "ActionController::Metal", name: "headers", gem: "actionpack", path: METAL, shape: shape, type: "#{shape} -> ::Hash[untyped, untyped]",
                                          defined_by: Sigfactory::TreeDigest.of(node, result.source.encoding), statement: HEADERS, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)], guards: [], assumed: [])
  end

  def test_a_method_a_delegate_line_defines_is_typed_while_that_line_defines_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/orders_controller.rb", CONTROLLER)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      metal = File.join(dir, "sig/sigfactory/action_controller/metal.rbs")
      untyped = File.read(metal)[/^  def content_type: (.*) -> untyped$/, 1] or flunk("the skeleton writes no content_type, which the same line delegates")
      shape = untyped.sub(/ \?\{.*\z/, "")
      contracts = [headers(dir, shape)]

      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      held = facts.typed_methods.find { _1.name == "headers" }
      assert_equal ["defined", "actionpack", METAL, "statement", contracts.first.typed.first.defined_by], [held.state, held.gem, held.path, held.defined_as, held.defined_by]
      _, why, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes File.read(metal), "  def headers: #{shape} -> ::Hash[untyped, untyped]\n", why.lines.grep(/headers/).join

      Probe.write(dir, "config/initializers/headers.rb", <<~RUBY)
        ActiveSupport.on_load(:action_controller) do
          ActionController::Metal.class_eval { def headers(...) = response.headers }
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_match(/^  def headers: .* -> untyped$/, File.read(metal))
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "ActionController::Metal method headers: sigfactory has a type for it, and here it is defined in config/initializers/headers.rb, not in actionpack/#{METAL}, so it stays untyped\n"
    end
  end
  # A contract on Ruby's own reader of a variable, as attr_internal makes
  # AbstractController::Base#action_name: the booted shop says which
  # variable the reader reads, and the type stands while the method is
  # that reader and no file of the app writes the variable.
  def action_names(dir)
    path = "AbstractController::Base#controller_path@0"
    body = Sigfactory::Bodies.of(File.read(shop_file(dir, "actionpack", PATHS))).find { _1.key == path }.digest
    [C::Contract.new(name: "action names", premises: [premise("actionpack", PATHS, path, [body])],
                     typed: [C::Member.new(owner: "AbstractController::Base", name: "action_name", gem: "actionpack", path: PATHS, shape: "()", type: "() -> ::String",
                                           defined_by: nil, statement: nil, reads: "@_action_name", reaches: nil, writers: [], generator: nil, expands: nil)],
                     guards: [],
                     assumed: ["the controller runs inside a request that dispatch set"])]
  end

  def test_flash_restoration_can_be_separate_from_parsing
    guard = Sigfactory::Workspace::SPELLED.fetch("ActionDispatch::Flash::FlashHash#now")
    assert_match guard, "YAML.load_stream(data).first.now"
    assert_match guard, "Psych.parse(data).to_ruby.now"
    assert_match guard, "Psych.parse_stream(data).children.first.to_ruby.now"
    assert_match guard, "reader = YAML"
    assert_match guard, "Marshal.restore(bytes)"
    assert_match guard, '"--- !ruby/object:ActionDispatch::Flash::FlashHash"'
    refute_match guard, "YAML.dump(options)"
    refute_match guard, "Marshal.dump(settings)"
  end

  def test_a_copy_of_a_loaded_flash_needs_the_original_dup
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory/action_dispatch/flash/flash_hash.rbs")
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_includes File.read(path), "  def now: () ?{ (?) -> untyped } -> ::ActionDispatch::Flash::FlashNow\n"

      # initialize_copy stores what the loaded object's dup returns.
      Probe.write(dir, "app/services/copied_flash.rb", <<~RUBY)
        class CopiedFlash
          Box = Struct.new(:flash)
          def call
            flash = ActionDispatch::Flash::FlashHash.new
            loaded = flash.now
            def loaded.dup = Box.new(nil)
            flash.dup.now
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))

      # A direct call writes @now before the copy raises. The value stays.
      Probe.write(dir, "app/services/copied_flash.rb", <<~RUBY)
        class CopiedFlash
          def call
            flash = ActionDispatch::Flash::FlashHash.new
            def Time.now_is_loaded? = true
            flash.send(:initialize_dup, Time) rescue nil
            flash.now
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))

      Probe.write(dir, "app/services/copied_flash.rb", <<~RUBY)
        class CopiedFlash
          class ::ActionDispatch::Flash::FlashHash
            FlashNow = Struct.new(:flash)
          end
          def call = ActionDispatch::Flash::FlashHash.new.now
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))

      Probe.write(dir, "app/services/copied_flash.rb", <<~'RUBY')
        class CopiedFlash
          def call
            flash = ActionDispatch::Flash::FlashHash.new
            ActionDispatch::Flash::FlashHash.const_set("Flash\x4eow", Struct.new(:flash))
            flash.now
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))

      Probe.write(dir, "app/services/copied_flash.rb", <<~'RUBY')
        class CopiedFlash
          def call
            Psych.safe_load("--- !ruby/object:ActionDispatch::Flash::FlashHash\nnow: 42\n",
              permitted_classes: [ActionDispatch::Flash::FlashHash]).now
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))

      Probe.write(dir, "app/services/copied_flash.rb", <<~'RUBY')
        class CopiedFlash
          def call(data)
            Psych.parse(data).to_ruby.now
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_match(/^  def now: .* -> untyped$/, File.read(path))
    end
  end

  def test_a_reader_is_typed_while_it_reads_the_variable_that_only_the_library_writes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      contracts = action_names(dir)
      base = File.join(dir, "sig/sigfactory/abstract_controller/base.rbs")
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      held = Sigfactory::Workspace.new(dir).facts.typed_methods.find { _1.name == "action_name" }
      assert_equal ["defined", "@_action_name"], [held.state, held.reads]
      assert_includes File.read(base), "  def action_name: () -> ::String\n"
      code, out, = Shop.sigfactory(dir, "assumed", contracts: contracts)
      assert_equal 0, code
      assert_includes out, "AbstractController::Base#action_name: the controller runs inside a request that dispatch set\n"

      # A file of the app writes the variable too.
      Probe.write(dir, "app/services/renamer.rb", <<~RUBY)
        class Renamer
          def rename(controller) = controller.instance_variable_set(:@_action_name, :index)
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_match(/^  def action_name: \(\) .* -> untyped$/, File.read(base))
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "AbstractController::Base method action_name: sigfactory has a type for it as a reader of @_action_name, " \
                           "and a file of the app writes @_action_name (app/services/renamer.rb), so it stays untyped\n"
      _, out, = Shop.sigfactory(dir, "assumed", contracts: contracts)
      refute_includes out, "action_name"
      File.delete(File.join(dir, "app/services/renamer.rb"))

      # The app makes the name a def.
      Probe.write(dir, "config/initializers/action_name.rb", <<~RUBY)
        ActiveSupport.on_load(:action_controller) do
          AbstractController::Base.class_eval { def action_name = @_action_name.to_s }
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_nil Sigfactory::Workspace.new(dir).facts.typed_methods.find { _1.name == "action_name" }.reads
      assert_match(/^  def action_name: \(\) .* -> untyped$/, File.read(base))
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "AbstractController::Base method action_name: sigfactory has a type for it, and here it is no attribute reader of @_action_name, which the type is for, so it stays untyped\n"
    end
  end

  # A contract on the methods one def of a library makes for each value of
  # the app, as Devise's define_helpers makes current_user for each
  # mapping. The shop's lock holds no Devise, so this test stands in for
  # both halves, and the shipped Devise rows are held to their archive by
  # the builder's own test. The mappings are a stand-in Devise module
  # that answers `mappings` as Devise does, and the generator is Action
  # View's register_detail, which makes `def <name>` in its own body
  # through module_eval with its own file and line, as define_helpers
  # does. The type is invented.
  LOOKUP = "lib/action_view/lookup_context.rb"
  REGISTER = "ActionView::LookupContext.register_detail@0"
  ACCESSORS = "ActionView::LookupContext::Accessors"
  MAPPINGS = <<~RUBY
    module Devise
      Mapping = Struct.new(:name, :class_name)

      def self.mappings = { customer: Mapping.new(:customer, "Customer") }
    end

    ActionView::LookupContext.register_detail(:customer) { [] }
  RUBY

  def details(dir)
    body = Sigfactory::Bodies.of(File.read(shop_file(dir, "actionview", LOOKUP))).find { _1.key == REGISTER }.digest
    [C::Contract.new(name: "details", premises: [premise("actionview", LOOKUP, REGISTER, [body])],
                     typed: [C::Member.new(owner: ACCESSORS, name: "%{scope}", gem: "actionview", path: LOOKUP, shape: "()", type: "() -> ::%{model}?",
                                           defined_by: nil, statement: 'def #{name}', reads: nil, writers: [], generator: REGISTER, expands: "devise_mappings",
                                           reaches: "@%{scope}_seen")],
                     guards: [],
                     assumed: ["each mapping keeps its class"])]
  end

  def test_a_method_a_reviewed_def_makes_for_each_mapping_is_typed_while_that_def_made_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/mappings.rb", MAPPINGS)
      contracts = details(dir)
      accessors = File.join(dir, "sig/sigfactory/action_view/lookup_context/accessors.rbs")
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal({ "devise_mappings" => [{ "scope" => "customer", "model" => "Customer" }] }, facts.expansions)
      held = facts.typed_methods.find { _1.name == "customer" } or flunk("the app was not asked about customer")
      assert_equal [ACCESSORS, "defined", "actionview", LOOKUP, "generated", REGISTER], [held.owner, held.state, held.gem, held.path, held.defined_as, held.defined_by]
      _, why, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes File.read(accessors), "  def customer: () -> ::Customer?\n", why.lines.grep(/customer/).join
      _, out, = Shop.sigfactory(dir, "assumed", contracts: contracts)
      assert_includes out, "#{ACCESSORS}#customer: each mapping keeps its class\n"

      # A file of the app writes the variable the made method keeps its
      # value in.
      Probe.write(dir, "app/services/seer.rb", <<~RUBY)
        class Seer
          def see(context) = context.instance_variable_set(:@customer_seen, true)
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_match(/^  def customer: \(\) .* -> untyped$/, File.read(accessors))
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "#{ACCESSORS} method customer: sigfactory has a type for it as a method that reads @customer_seen, and a file of the app writes @customer_seen (app/services/seer.rb), so it stays untyped\n"
      File.delete(File.join(dir, "app/services/seer.rb"))

      # The app makes the method with a def of its own, after the mapping
      # made it: initializers run in the order of their names.
      Probe.write(dir, "config/initializers/plain_customer.rb", <<~RUBY)
        ActionView::LookupContext::Accessors.module_eval { def customer = @details[:customer] }
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_match(/^  def customer: \(\) .* -> untyped$/, File.read(accessors))
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "#{ACCESSORS} method customer: sigfactory has a type for it, and here it is defined in config/initializers/plain_customer.rb, not in actionview/#{LOOKUP}, so it stays untyped\n"
    end
  end

  SHIPMENT = <<~RUBY
    class Shipment < ApplicationRecord
      delegated_type :contents, types: %w[Crate Bundles::Envelope], optional: true
    end
  RUBY

  SHIPMENT_LABEL = <<~RUBY
    class ShipmentLabel
      def label
        shipment = Shipment.new
        return "crate" if shipment.crate?
        shipment.bundles_envelope&.sealed
        shipment.crate&.widht
      end
    end
  RUBY

  DELIVERIES = <<~SCHEMA
      create_table "shipments", force: :cascade do |t|
        t.string "contents_type"
        t.integer "contents_id"
      end

      create_table "crates", force: :cascade do |t|
        t.integer "width"
      end

      create_table "envelopes", force: :cascade do |t|
        t.boolean "sealed"
      end
    end
  SCHEMA

  # The shipped readers of a delegated type, in a copy of the shop with a
  # model that declares one: a query for each listed class, and a reader
  # that gives that class or nil. The role itself stays untyped, because
  # Active Record does not hold its type to the list.
  def test_the_shipped_contracts_type_the_readers_of_a_delegated_type
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      schema = File.join(dir, "db/schema.rb")
      File.write(schema, File.read(schema).sub(/^end\n\z/, DELIVERIES))
      Probe.write(dir, "app/models/shipment.rb", SHIPMENT)
      Probe.write(dir, "app/models/crate.rb", "class Crate < ApplicationRecord\nend\n")
      Probe.write(dir, "app/models/bundles.rb", "module Bundles\nend\n")
      Probe.write(dir, "app/models/bundles/envelope.rb", "class Bundles::Envelope < ApplicationRecord\n  self.table_name = \"envelopes\"\nend\n")
      Probe.write(dir, "app/services/shipment_label.rb", SHIPMENT_LABEL)
      output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "bin/rails", "db:schema:load", chdir: dir, unsetenv_others: true)
      assert status.success?, output
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
      assert_equal [{ "listed" => "Bundles::Envelope", "model" => "Shipment", "singular" => "bundles_envelope" },
                    { "listed" => "Crate", "model" => "Shipment", "singular" => "crate" }],
                   facts.expansions.fetch("delegated_types").sort_by { _1.fetch("listed") }
      signature = File.read(File.join(dir, "sig/sigfactory/shipment.rbs"))
      _, why, = Shop.sigfactory(dir, "untyped")
      assert_includes signature, "  def crate?: () -> bool\n", why.lines.grep(/crate/).join
      assert_includes signature, "  def crate: () -> ::Crate?\n"
      assert_includes signature, "  def bundles_envelope: () -> ::Bundles::Envelope?\n"
      assert_match(/^  def contents: \(\) .*-> untyped$/, signature)
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/shipment_label.rb")
      assert_equal 1, status, out
      assert_equal ["app/services/shipment_label.rb:6:4: [error] Type `::Crate` does not have method `widht`\n"],
                   out.lines.grep(/shipment_label/)
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out, "Shipment#crate:"
    end
  end

  # A guard whose callback, reader, and test a reviewed def of a library
  # makes for each mapping, as Devise's define_helpers makes
  # authenticate_user!, current_user, and user_signed_in?. Action View's
  # register_detail stands in for that def, as in the test of made
  # methods above, so the names are plain. The controller reads the
  # reader only after the callback, so the checker reads it there as the
  # mapping's class, and refuses a method that class lacks.
  GUARD_MAPPINGS = <<~RUBY
    module Devise
      Mapping = Struct.new(:name, :class_name)

      def self.mappings = { customer: Mapping.new(:customer, "Customer") }
    end

    %i[customer customer_signed admit_customer].each { ActionView::LookupContext.register_detail(_1) { [] } }
  RUBY
  COUNTERS = <<~RUBY
    class CountersController < ActionController::Base
      before_action :admit_customer, except: [:index]

      def show
        customer.nickame
      end

      def index
        customer.nickame
      end
    end
  RUBY

  def guarded(dir)
    body = Sigfactory::Bodies.of(File.read(shop_file(dir, "actionview", LOOKUP))).find { _1.key == REGISTER }.digest
    guard = C::Guard.new(owner: "ActionView::LookupContext::Accessors", gem: "actionview", path: LOOKUP, callback: "admit_%{scope}", callback_shape: "()",
                         reader: "%{scope}", test: "%{scope}_signed", type: "() -> ::%{model}", clears: [], calls: [], kept: nil, generator: REGISTER, expands: "devise_mappings")
    [C::Contract.new(name: "admits", premises: [C::Premise.new(gem: "actionview", path: LOOKUP, key: REGISTER, bodies: [body])], typed: [], guards: [guard],
                     assumed: ["each mapping keeps its class"])]
  end

  def test_a_def_that_runs_only_after_the_guard_reads_the_reader_without_nil
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/mappings.rb", GUARD_MAPPINGS)
      Probe.write(dir, "app/controllers/counters_controller.rb", COUNTERS)
      contracts = guarded(dir)
      assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: contracts).first
      assert_includes File.read(File.join(dir, "sig/sigfactory/_guards.rbs")), "    interface _AdmitCustomer\n      def customer: () -> ::Customer\n"
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/counters_controller.rb", contracts: contracts)
      assert_equal ["app/controllers/counters_controller.rb:5:13: [error] Type `::Customer` does not have method `nickame`\n"], out.lines.grep(/counters_controller.*nickame/)

      # A callback of the app's own guards only with a body of one
      # statement that stops the request.
      Probe.write(dir, "app/controllers/counters_controller.rb", COUNTERS.sub("  def index", "  def admit_customer\n    head :forbidden unless customer_signed\n  end\n\n  def index"))
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/counters_controller.rb", contracts: contracts)
      assert_equal 1, out.lines.grep(/counters_controller.rb:5:13: .*::Customer/).size
      Probe.write(dir, "app/controllers/counters_controller.rb", COUNTERS.sub("  def index", "  def admit_customer\n    cookies[:seen] = 1\n    head :forbidden unless customer_signed\n  end\n\n  def index"))
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/counters_controller.rb", contracts: contracts)
      assert_empty out.lines.grep(/::Customer/)
      _, out, = Shop.sigfactory(dir, "untyped", contracts: contracts)
      assert_includes out, "CountersController callback admit_customer (app/controllers/counters_controller.rb:8): admit_customer has 2 statements"
    end
  end

  # A premise on a value that no def holds: the terminator Rails stops a
  # controller's before callbacks with. Every controller class the app
  # holds is asked, and one that defines the chain again holds its own.
  CALLBACKS = "lib/abstract_controller/callbacks.rb"
  TERMINATOR = "ActionController process_action terminator"

  def test_the_terminator_of_each_controller_is_the_lambda_that_was_checked
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/counters_controller.rb", COUNTERS)
      source = File.read(shop_file(dir, "actionpack", CALLBACKS))
      line = source.lines.index { _1.include?("terminator: ->") } or flunk("no terminator in #{CALLBACKS}")
      digest = Sigfactory::Bodies.lambda_at(source, line + 1) or flunk("no digest")
      contracts = [C::Contract.new(name: "halts", premises: [premise("actionpack", CALLBACKS, TERMINATOR, [digest])], typed: [], guards: [], assumed: [])]
      answer = lambda do
        assert_equal 0, Shop.sigfactory(dir, "facts", contracts: contracts).first
        facts = Sigfactory::Workspace.new(dir).facts or flunk("no facts")
        facts.bodies.find { _1.key == TERMINATOR }.then { [_1.digest, _1.state, _1.detail] }
      end
      assert_equal [digest, "active", nil], answer.call

      Probe.write(dir, "app/controllers/counters_controller.rb", COUNTERS.sub("  before_action", "  define_callbacks :process_action, terminator: ->(_, result) { result.call; false }\n  before_action"))
      assert_equal [nil, "displaced", "CountersController holds one from app/controllers/counters_controller.rb"], answer.call
    end
  end
  # A route host can be autoloaded outside the paths the checker reads.
  # The class body and the singleton body put helpers on opposite sides.
  def test_route_mixins_on_a_loaded_class
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/shop_links.rb", <<~RUBY)
        class ShopLinks
          class << self
            include Rails.application.routes.url_helpers
          end
        end
      RUBY
      Probe.write(dir, "app/models/cart_links.rb", <<~RUBY)
        class CartLinks
          include Rails.application.routes.url_helpers
        end
      RUBY
      Probe.write(dir, "app/models/receipt_links.rb", <<~RUBY)
        class ReceiptLinks
          def show
            ShopLinks.order_path(1)
            CartLinks.new.order_url(1)
            ShopLinks.new.order_path(1)
            CartLinks.order_url(1)
          end
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_includes facts.route_extensions, "ShopLinks"
      hosts = Sigfactory::Workspace.new(dir).outlines(facts, [])
      assert_equal ["ShopLinks"], hosts.map(&:name)
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/receipt_links.rb")
      assert_equal 1, status, err
      assert_equal %w[5 6], out.scan(/receipt_links\.rb:(\d+):/).flatten, out
    end
  end

  BATCHES = "lib/active_record/relation/batches.rb"
  QUERYING = "lib/active_record/querying.rb"
  BATCH_PROBE = <<~RUBY
    class BatchProbe
      def through_class = Order.find_each { |order| order.totl }

      # The class gives its relation or, inside an association's scoping,
      # its association relation, which the contract does not type.
      def through_relation(relation)
        relation.find_each { |order| order.totl }
      end
    end
  RUBY

  # A contract on find_each of each model's relation, which Active Record
  # answers with the def of ActiveRecord::Batches, and of each model's
  # own object, which answers with the delegate line of
  # ActiveRecord::Querying. The template owner is filled with every model,
  # each answer is that def or line, with its parameters, and the premise
  # is the ancestor's body.
  # @rbs dir: String
  # @rbs shapes: Hash[String, String]
  # @rbs defined_by: String?
  # @rbs bodies: Array[String]?
  def batch_contract(dir, shapes: {}, defined_by: nil, bodies: nil)
    key = "ActiveRecord::Batches#find_each@0"
    digest = Sigfactory::Bodies.of(File.read(shop_file(dir, "activerecord", BATCHES))).find { _1.key == key }.digest
    member = lambda do |owner, ancestor, path, shape, by|
      C::Member.new(owner: owner, name: "find_each", gem: "activerecord", path: path, shape: shapes.fetch(owner, "()"),
                    type: "#{shape} { (::%{model}) -> void } -> nil", defined_by: by, statement: nil, reads: nil, reaches: nil, writers: [],
                    generator: nil, expands: "models", answered_by: ancestor)
    end
    C::Contract.new(
      name: "batches",
      premises: [premise("activerecord", BATCHES, key, bodies || [digest])],
      typed: [member.("%{model}::ActiveRecord_Relation", "ActiveRecord::Batches", BATCHES, "(**untyped)", nil),
              member.("%{model}::<<self", "ActiveRecord::Querying", QUERYING, "(**untyped)", defined_by)],
      guards: [],
      assumed: []
    )
  end

  def test_a_class_made_for_each_model_takes_the_type_of_the_def_it_answers_with
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/services/batch_probe.rb", BATCH_PROBE)
      Probe.write(dir, "sig/batch_probe.rbs", "class BatchProbe\n  def through_relation: (::Order::ActiveRecord_Relation relation) -> untyped\nend\n")
      declared = Sigfactory::Declarations.read(dir, [])
      facts = Sigfactory::Workspace.new(dir, contracts: [batch_contract(dir)]).fresh_facts(declared, libraries: false)
      assert_includes facts.expansions.fetch("models"), { "model" => "Order" }
      answers = facts.typed_methods.to_h { [_1.owner, _1] }
      relation = answers.fetch("Order::ActiveRecord_Relation")
      object = answers.fetch("Order::<<self")
      assert_equal ["defined", "activerecord", BATCHES, "def", nil, []], [relation.state, relation.gem, relation.path, relation.defined_as, relation.defined_by, relation.ahead]
      assert_equal ["defined", "activerecord", QUERYING, "statement", []], [object.state, object.gem, object.path, object.defined_as, object.ahead]
      shapes = [relation, object].to_h { [_1.owner.sub("Order", "%{model}"), Sigfactory::Signatures.parameters(_1.parameters || flunk("no parameters"))] }
      assert_match(/\A\(\?start: untyped, \?finish: untyped, \?batch_size: untyped/, shapes.fetch("%{model}::ActiveRecord_Relation"))

      contracts = [batch_contract(dir, shapes:, defined_by: object.defined_by)]
      status, _, err = Shop.sigfactory(dir, "rbs", contracts: contracts)
      assert_equal [0, ""], [status, err]
      order = File.read(File.join(dir, "sig/sigfactory/order.rbs"))
      assert_includes order, "  def find_each: (**untyped) { (::Order) -> void } -> nil\n"
      assert_includes order, "  def self.find_each: (**untyped) { (::Order) -> void } -> nil\n"
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/batch_probe.rb", contracts: contracts)
      assert_equal %w[2 7], out.scan(/batch_probe\.rb:(\d+):\d+: \[error\] Type `::Order` does not have method `totl`/).flatten, out

      # The same contract checked on another body of the ancestor's def.
      unchecked = [batch_contract(dir, shapes:, defined_by: object.defined_by, bodies: ["0" * 64])]
      assert_equal 0, Shop.sigfactory(dir, "rbs", contracts: unchecked).first
      refute_includes File.read(File.join(dir, "sig/sigfactory/order.rbs")), "{ (::Order) -> void } -> nil"
      _, out, = Shop.sigfactory(dir, "untyped", "--all", contracts: unchecked)
      assert_match(/method find_each: sigfactory types it only while ActiveRecord::Batches#find_each of activerecord is the method it checked/, out)
    end
  end
  FACTORIES = <<~RUBY
    FactoryBot.define do
      factory :customer do
        name { "Aki" }
        caption "wrong"
        after(:create) { |customer| customer.nope }
        trait :quiet do
          label { name.upcase }
        end
      end
    end
  RUBY

  # FactoryBot answers each name a definition file calls on its proxy in
  # method_missing, so the facts hold the names the app's files call, and
  # the skeleton of the proxy declares them with the types of the blocks.
  def test_the_shipped_contract_declares_the_attributes_of_the_definition_files
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", FACTORIES)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      names = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS))).dig("expansions", "factory_attributes").map { _1.fetch("accessor") }
      # factory, trait, and after are the proxy's own, so they are no attributes.
      assert_equal %w[caption label name], names
      proxy = File.read(File.join(dir, "sig/sigfactory/factory_bot/definition_proxy.rbs"))
      assert_includes proxy, "  def caption: (?nil, *untyped) ?{ (untyped) [self: ::FactoryBot::Evaluator] -> untyped } -> untyped | (::Hash[untyped, untyped], *untyped) -> untyped\n"
      refute_includes proxy, "  def nope: "
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "test/factories/customers.rb")
      assert_equal 1, status
      # The block of label reads name, an attribute of the factory around it,
      # which its evaluator answers (FactoryNames).
      assert_equal ["test/factories/customers.rb:4:4: [error] Cannot find compatible overloading of method `caption` of type `::FactoryBot::DefinitionProxy`\n"],
                   out.lines.grep(/customers\.rb/)
    end
  end

  TRAITS = <<~RUBY
    FactoryBot.define do
      trait(:named) { name { "Rin" } }
      factory :customer do
        name { "Aki" }
        email { "aki@example.com" }
        trait(:draft) { to_create { |customer| customer.save(validate: false) } }
        trait(:quiet) { email { "quiet@example.com" } }
        trait(:both) { quiet }
        trait(:told) { after(:create) { |customer| customer.reload } }
      end
      factory :passing_customer, class: "Customer" do
        skip_create
        trait(:kept) { to_create(&:save!) }
      end
    end
  RUBY

  def test_an_inherited_factory_call_uses_the_strategy_on_the_child
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/made_customers.rb", <<~RUBY)
        class MadeCustomers
          include FactoryBot::Syntax::Methods
          extend FactoryBot::Syntax::Methods
          def made = create_list(:customer, 2).fetch(1)
          def built = build_pair(:customer).fetch(0)
          def self.made = create_pair(:customer).fetch(0)
          def self.built = build_list(:customer, 2).fetch(1)
        end
        class SpecialCustomers < MadeCustomers
          private def create(*) = 7
          def self.build(*) = 8
        end
      RUBY
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      signatures = File.read(File.join(dir, "sig/sigfactory/made_customers.rbs"))
      assert_match(/def made: .* -> untyped$/, signatures)
      assert_match(/def built: .* -> \(?::Customer\b/, signatures)
      assert_match(/def self\.made: .* -> ::Customer$/, signatures)
      assert_match(/def self\.built: .* -> untyped$/, signatures)
    end
  end

  def test_a_literal_factory_in_a_memoized_helper
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true\nSigfactory.infer_types = false" }
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "spec/rails_helper.rb", <<~RUBY)
        require "rspec/rails"
        RSpec.configure do |config|
          config.include FactoryBot::Syntax::Methods
        end
      RUBY
      Probe.write(dir, "spec/contacts_spec.rb", <<~RUBY)
        require "rails_helper"
        RSpec.describe Customer do
          let(:buyer) { create(:customer) }
          it "reads a record" do
            buyer.name
            buyer.nme
          end
          let(:named) { create(:customer, name: "Alice") }
          it("checks attributes") { named.nme }
          let(:quiet) { create(:customer, :quiet) }
          it("checks a trait") { quiet.nme }
          let(:combined) { create(:customer, :both) }
          it("leaves an unresolved trait alone") { combined.nme }
          let(:another) { create(:customer, name: buyer.name, preferences: [false]) }
          it("checks a chained attribute") { another.nme }
          let(:recent) { create(:customer, created_at: (1 + 2).days.ago) }
          it("checks an expression") { recent.nme }
          let(:email) { "another@example.com" }
          let(:contact) { create(:customer, email:) }
          it("checks a shorthand attribute") { contact.nme }
          context "with a different buyer" do
            let(:buyer) { "guest" }
            it("reads a label") { buyer.upcase }
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "spec/contacts_spec.rb")
      assert_match(/contacts_spec\.rb:6:.*Customer.*nme/, out, err)
      assert_match(/contacts_spec\.rb:9:.*Customer.*nme/, out, err)
      assert_match(/contacts_spec\.rb:11:.*Customer.*nme/, out, err)
      assert_match(/contacts_spec\.rb:15:.*Customer.*nme/, out, err)
      assert_match(/contacts_spec\.rb:17:.*Customer.*nme/, out, err)
      assert_match(/contacts_spec\.rb:20:.*Customer.*nme/, out, err)
      refute_match(/contacts_spec\.rb:(5|13|23):/, out, err)
    end
  end

  def test_factory_collections_use_the_strategy_on_the_receiver
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/made_customers.rb", <<~RUBY)
        class MadeCustomers
          include FactoryBot::Syntax::Methods
          def plain = create_list(:customer, 2).fetch(1).nme
          def pair = create_pair(:customer).fetch(1).nme
        end
        class LocalCustomers < MadeCustomers
          private def create(*) = 7
          def list = create_list(:customer, 2).fetch(1).nme
          def pair = create_pair(:customer).fetch(1).nme
          def other = build_list(:customer, 2).fetch(1).nme
        end
        module LocalStrategy
          def build(*) = 8
        end
        class MixedCustomers
          include FactoryBot::Syntax::Methods
          include LocalStrategy
          def list = build_list(:customer, 2).fetch(1).nme
          def pair = build_pair(:customer).fetch(1).nme
          def other = create_pair(:customer).fetch(1).nme
        end
        class ExtendedCustomers
          extend FactoryBot::Syntax::Methods
          def self.create(*) = 9
          def self.list = create_list(:customer, 2).fetch(1).nme
          def self.pair = create_pair(:customer).fetch(1).nme
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/made_customers.rb")
      assert_equal [3, 4, 10, 20], out.scan(/made_customers\.rb:(\d+):\d+: \[error\] Type `.*` does not have method `nme`/).flatten.map(&:to_i).sort, out
    end
  end

  # Here :kept_on names :late, which only the second factory defines so that
  # it skips the save: which one it finds depends on who ran first with it.
  NAMING_TRAITS = <<~RUBY
    FactoryBot.define do
      trait(:kept_on) { late }
      factory :customer do
        name { "Aki" }
        email { "aki@example.com" }
        trait(:late) { name { "Rin" } }
        trait(:quiet) { email { "quiet@example.com" } }
      end
      factory :kept_customer, class: "Customer", traits: [:kept_on] do
        name { "Aki" }
        email { "kept@example.com" }
        trait(:late) { name { "Rin" } }
      end
      factory :unsaved_customer, class: "Customer" do
        trait(:late) { skip_create }
      end
    end
  RUBY

  def test_a_trait_of_no_factory_that_names_another_gives_no_saved_record
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", NAMING_TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/made_customers.rb", <<~RUBY)
        class MadeCustomers
          include FactoryBot::Syntax::Methods

          def plain = create(:customer).nme
          def quiet = create(:customer, :quiet).nme
          def kept_on = create(:customer, :kept_on).nme
          def base = create(:kept_customer).nme
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/made_customers.rb")
      saved, unsaved = "::Customer", "(::Customer & ::Customer::_Unsaved)"
      assert_equal({ 4 => saved, 5 => saved, 6 => unsaved, 7 => unsaved },
                   out.scan(/made_customers\.rb:(\d+):\d+: \[error\] Type `(.*)` does not have method `nme`/).to_h { |line, type| [line.to_i, type] }, out)
    end
  end

  def test_super_can_return_a_list_that_the_override_shortens
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/kit.rb", <<~RUBY)
        class ParentKit
          include FactoryBot::Syntax::Methods
          def pair
            a, b = create_list(:customer, 2)
            b.name
          end
        end
        class Kit < ParentKit
          def create_list(*)
            rows = super(:customer, 2)
            rows.clear
            a, b = rows
            b.name
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/kit.rb")
      assert_match(/kit\.rb:13:.*nil.*name/, out, err)
    end
  end

  def test_a_literal_list_length_fills_only_the_targets_it_has
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/listed_customers.rb", <<~RUBY)
        class ListedCustomers
          include FactoryBot::Syntax::Methods

          def known
            a, b, c = create_list(:customer, 3)
            c.name
            b.nme
          end

          def short
            a, b, c = create_list(:customer, 2)
            c.name
          end

          def unknown
            a, b, c = create_list(:customer, rand(4))
            c.name
          end

          def with_block
            create_list(:customer, 3) { |record| record.name }.nme
          end

          def longer
            create_list(:customer, 5).nme
          end

          def cleared
            records = create_list(:customer, 4)
            records.clear
            a, b, c = records
            c.name
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/listed_customers.rb")
      assert_match(/listed_customers\.rb:7:.*Customer.*nme/, out, err)
      refute_match(/listed_customers\.rb:6:/, out, err)
      assert_match(/listed_customers\.rb:12:.*nil.*name/, out, err)
      assert_match(/listed_customers\.rb:17:.*nil.*name/, out, err)
      assert_match(/listed_customers\.rb:21:.*Array.*Customer.*nme/, out, err)
      assert_match(/listed_customers\.rb:25:.*Array.*Customer.*nme/, out, err)
      assert_match(/listed_customers\.rb:32:.*nil.*name/, out, err)
    end
  end

  # A trait that changes how a factory saves takes the saved record from the
  # calls that name it, and from no other. A trait that names another trait
  # is in no list, so a call with it keeps the farthest type.
  def test_a_call_that_names_traits_gets_the_record_those_traits_leave
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "test/factories/customers.rb", TRAITS)
      Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
      Probe.write(dir, "app/services/made_customers.rb", <<~RUBY)
        class MadeCustomers
          include FactoryBot::Syntax::Methods

          def plain = create(:customer).nme
          def quiet = create(:customer, :quiet, "named", name: "Rin").nme
          def told = create(:customer, :quiet, :told).nme
          def draft = create(:customer, :quiet, :draft).nme
          def both = create(:customer, :both).nme
          def any(name) = create(:customer, name).nme
          def list = create_list(:customer, 2, :quiet).nme
          def passing = create(:passing_customer).nme
          def kept = create(:passing_customer, :kept).nme
          def built = build(:customer, :quiet).nme
        end
      RUBY
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/made_customers.rb")
      saved, unsaved = "::Customer", "(::Customer & ::Customer::_Unsaved)"
      # The line of `any` is missing: nothing says which trait it names.
      assert_equal({ 4 => saved, 5 => saved, 6 => saved, 7 => unsaved, 8 => unsaved, 10 => "::Array[::Customer]", 11 => unsaved, 12 => unsaved, 13 => unsaved },
                   out.scan(/made_customers\.rb:(\d+):\d+: \[error\] Type `(.*)` does not have method `nme`/).to_h { |line, type| [line.to_i, type] }, out)
    end
  end
end
