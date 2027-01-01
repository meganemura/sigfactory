# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The types of values that a library holds for a controller, a mailer, or
# the application: cookies and their jars, the body of a sent file, the keys
# and the verifiers of the application, and a mailer's message. Each test
# hands Workspace#written_variables small texts and asks whether what the
# texts do takes the type away.
class LibraryValuesTest < Minitest::Test
  SHIPPED = Sigfactory::Contracts.shipped.select { _1.name.start_with?("actionpack/flash_and_session", "actionpack/cookies", "actionpack/sent_files", "railties/application_keys", "railties/application_routes", "actionpack/controller_helpers", "actionmailer/mailer_mail") }
  MEMBERS = Sigfactory::Contracts.expand(SHIPPED, Shop.facts.expansions).flat_map(&:typed)

  # The keys under which the check finds a place that takes the member's
  # type away, as Signatures reads them.
  def self.keys(member)
    [member.method_name, member.reads, member.reaches, *member.writers, *[member.name, *member.calls.map { _1.split("#", 2).last }].map { Sigfactory::Signatures.call_key(member, _1) },
     *member.makes.map { "#{Sigfactory::Contracts.factory(_1)}#new" }].compact
  end

  def found(files, facts = Shop.facts, checked: nil)
    Dir.mktmpdir do |root|
      files.each do |path, code|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, code)
      end
      Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, checked || files.keys.grep(%r{\A(?:app|lib)/.*\.rb\z}), facts)
    end
  end

  def withheld?(method, text)
    member = MEMBERS.find { _1.method_name == method } or flunk "no contract types #{method}"
    places = found(text.is_a?(Hash) ? text : { "app/models/late.rb" => text })
    self.class.keys(member).any? { places.key?(_1) }
  end

  def assert_withheld(method, *texts) = assert_empty(texts.reject { withheld?(method, _1) }, "#{method} keeps the type")

  def assert_kept(method, *texts) = assert_empty(texts.select { withheld?(method, _1) }, "#{method} loses the type")

  MAIL = "ActionMailer::Base#mail"

  def test_a_checked_mailbox_example_can_run_on_a_mailer
    path = "spec/mailers/quiet_spec.rb"
    ["process(:quiet)", "mail = process(:quiet)"].each do |call|
      source = <<~SPEC
        RSpec.describe QuietMailer do
          def self.it(&body) = QuietMailer.new.instance_exec(&body)
          it do
            #{call}
            message
          end
        end
      SPEC
      assert_equal path, found({ path => source }, checked: [path])["process"], call
    end
  end

  # A mailer's process asks for the name of the action, so Ruby raises on a
  # call with nothing in its parentheses before the body runs.
  def test_a_call_with_no_argument_writes_no_message
    assert_kept(MAIL,
                "def read(parser) = parser.process", "def read(parser) = parser.process()", "def read(parser) = parser&.process",
                "def read(parser) = parser.process { |row| row }", "def read(parser, &block) = parser.process(&block)",
                "class Import\n  def run = process\n  def process = 7\nend",
                "class Import\n  def process(rows = [], *rest) = rows\n  def run = process\nend")
  end

  def test_a_call_that_may_hand_an_argument_on_counts
    assert_withheld(MAIL,
                    "def read(mailer) = mailer.process(:sent)", "def read(mailer, given) = mailer.process(*given)", "def read(mailer, given) = mailer.process(**given)",
                    "def read(mailer, ...) = mailer.process(...)", "def read(mailer) = mailer.send(:process, :sent)", "def read(mailer) = mailer.method(:process).call(:sent)",
                    "class Late < ActionMailer::Base\n  alias again process\n  def read = again(:sent)\nend",
                    "def read(mailer) = mailer.message = 7")
  end

  # A process of the app that hands an argument of its own to the mailer's
  # runs it on a call with none.
  def test_a_process_that_calls_super_may_give_the_argument
    assert_withheld(MAIL,
                    "class Late < ActionMailer::Base\n  def process(name = :sent) = super\n  def read = process\nend",
                    "class Late < ActionMailer::Base\n  def process(name = :sent, *)\n    rows.each { super }\n  end\n  def read = process\nend",
                    "class Late < ActionMailer::Base\n  define_method(:process) { |name = :sent| super(name) }\n  def read = process\nend",
                    "NAME = :process\nclass Late < ActionMailer::Base\n  define_method(NAME) { |name = :sent| super(name) }\n  def read = process\nend",
                    { "lib/late.rb" => "module Late\n  def process(name = :sent) = super\nend", "app/models/read.rb" => "def read(mailer) = mailer.process" })
  end

  JAR = "ActionController::Cookies#cookies"

  def test_the_three_flash_readers_share_the_request_header
    readers = %w[ActionController::Base#flash ActionView::Helpers::ControllerHelper#flash ActionDispatch::TestProcess#flash]
    readers.each do |reader|
      assert_kept(reader, "def show = flash.now[:notice]", "def save = flash[:notice] = 'ok'", "def inspect_request(request) = request.flash_hash", "def show = flash_hash = {}")
      assert_kept(reader, "def read(r) = r.get_header(ActionDispatch::Flash::KEY)",
                  "def compare(key) = key == ActionDispatch::Flash::KEY", "def compare(key) = ActionDispatch::Flash::KEY == key",
                  "def flash_hash = {}", "def flash=(value); @flash = value; end",
                  "def read(r) = r.env['action_dispatch.request.flash_hash']",
                  "def read(r) = r.env.fetch(ActionDispatch::Flash::KEY)", "# request.flash = {}")
      assert_kept(reader, "def clear(r) = r.flash = nil", "def clear(r) = r.flash = false",
                  "def clear(r) = r.set_header(ActionDispatch::Flash::KEY, nil)",
                  "def clear(r) = r.env[ActionDispatch::Flash::KEY] = false",
                  "def clear(r) = r.delete_header(ActionDispatch::Flash::KEY)",
                  "def read(r) = r.env.dig(ActionDispatch::Flash::KEY)")
      assert_withheld(reader,
                      "def swap(r) = r.env.fetch(ActionDispatch::Flash::KEY) { r.flash = {} }",
                      "def swap(r) = r.flash = (r.flash = {}; nil)",
                      "def swap(r) = r.set_header(ActionDispatch::Flash::KEY, r.get_header(ActionDispatch::Flash::KEY) || {})",
                      "def swap(r) = r.env[ActionDispatch::Flash::KEY] ||= {}",
                      "def swap(request) = request.flash = {}",
                      "def swap(request) = request.env['action_dispatch.request.flash_hash'] = {}",
                      "def swap(request) = request.set_header(ActionDispatch::Flash::KEY, {})",
                      %q{def swap(request) = request.send(:"fla#{:sh}=", {})},
                      %q{def swap(request) = request.env["action_dis#{("patch.request.fla")}sh_hash"] = {}},
                      "def swap(request) = request.public_send(:flash=, {})",
                      "def swap(request) = request.flash &&= {}",
                      "def swap(request) = request.env[\"action_dispatch.request.fla\" \"sh_hash\"] = {}",
                      "def swap(request) = request.env[\"action_dispatch.request.fla\\x73h_hash\"] = {}")
    end
    assert_kept("ActionController::Metal#session", "def swap(request) = request.flash = {}")
  end

  def test_the_private_cookies_of_a_controller
    assert_equal "() -> ::ActionDispatch::Cookies::CookieJar", MEMBERS.find { _1.method_name == JAR }&.type
    assert_match(/private def cookies: \(\) -> ::ActionDispatch::Cookies::CookieJar$/, File.read(File.join(Shop::DIR, "sig/sigfactory/action_controller/cookies.rbs")))
    assert_kept(JAR, "def label(jar) = jar.cookies", "def keep(request) = request.cookie_jar ||= {}", "def label(cookies) = cookies[:cookie_jar_name] = \"a\"")
    assert_withheld(JAR,
                    "def swap(request) = request.cookie_jar = {}", "def swap(request) = request.set_header(\"action_dispatch.cookies\", {})",
                    "def swap(request) = request.method(:cookie_jar=).call({})", "def swap(request) = request.env[\"action_dispatch.cookies\"] = {}",
                    "def swap(request, pair) = (request.cookie_jar, other = pair)", "def swap(request) = request.cookie_jar &&= {}",
                    "def swap(request) = request.env[\"action_dispatch\" \".cookies\"] = {}", "def swap(request) = request.env[\"action_dispatch\\x2ecookies\"] = {}",
                    "def swap(request) = allow(request).to(receive_messages(cookie_jar: {}))",
                    "def swap(controller) = controller.define_singleton_method(:cookies) { {} }",
                    "def swap(controller) = controller.singleton_class.send(:define_method, :cookies) { {} }",
                    { "app/models/loud.rb" => "module Loud\n  def cookies = {}\nend", "app/models/late.rb" => "def swap(controller) = controller.extend(Loud)" })
  end

  # A jar keeps each jar it makes, so a write of the variable, or another
  # class under the name, gives another object.
  def test_the_jars_a_jar_makes
    signed = "ActionDispatch::Cookies::ChainedCookieJars#signed"
    assert_kept(signed, "def label(cookies) = cookies.signed[:label]", "def keep(cookies) = cookies.signed.permanent[:label] = 7")
    assert_withheld(signed,
                    "def swap(cookies) = cookies.instance_variable_set(:@signed, 7)", "def swap(cookies) = cookies.instance_eval { @signed = 7 }",
                    "def swap(cookies) = cookies.method(:instance_variable_set).call(:@signed, 7)",
                    "def swap(cookies)\n  name = :@signed\n  cookies.instance_variable_set(name, 7)\nend",
                    "ActionDispatch::Cookies.const_set(:SignedKeyRotatingCookieJar, Loud)",
                    "class ActionDispatch::Cookies::CookieJar\n  def signed = 7\nend")
  end

  def test_the_body_of_a_sent_file
    sent = "ActionController::Instrumentation#send_file"
    assert_kept(sent, "def label(desk) = desk.send_file(\"label.png\")")
    assert_withheld(sent,
                    "def swap(controller) = controller.response = Loud.new", "def swap(controller) = controller.set_response!(Loud.new)",
                    "def swap(controller) = controller.define_singleton_method(:send_file) { |*| 7 }",
                    "ActionDispatch::Response.send(:remove_const, :FileBody)",
                    "class ActionDispatch::Response\n  FileBody = Loud\nend")
  end

  def test_the_keys_of_a_generator_the_app_makes
    key = "ActiveSupport::CachingKeyGenerator#generate_key"
    assert_kept(key, "def key = Rails.application.key_generator.generate_key(\"labels\", 32)", "KEYS = ActiveSupport::KeyGenerator.new(\"s\")")
    assert_withheld(key,
                    "KEYS = ActiveSupport::CachingKeyGenerator.new(Loud.new)", "include ActiveSupport\nKEYS = CachingKeyGenerator.new(Loud.new)",
                    { "config/initializers/keys.rb" => "KEYS = ActiveSupport::CachingKeyGenerator.new(Loud.new)" },
                    { "app/views/a.html.erb" => "<%= ActiveSupport::CachingKeyGenerator.new(Loud.new).generate_key(1) %>" },
                    "def swap(keys) = keys.instance_variable_get(:@cache_keys)[\"a\"] = 7", "def swap(keys) = keys.instance_eval { @key_generator = Loud.new }")
  end

  def test_the_table_of_the_verifiers
    verifier = "Rails::Application#message_verifier"
    assert_kept(verifier, "def verifier = Rails.application.message_verifier(:labels)")
    assert_withheld(verifier,
                    "Rails.application.message_verifiers[:labels] = Loud.new",
                    "def swap\n  table = Rails.application.message_verifiers\n  table[:labels] = Loud.new\nend",
                    { "config/initializers/verifiers.rb" => "Rails.application.message_verifiers[:labels] = Loud.new" },
                    "def swap = Rails.application.instance_variable_set(:@message_verifiers, {})",
                    "def swap = Rails.application.public_send(:message_verifiers)[:labels] = Loud.new")
  end

  # What an action of the app does to the values it reads.
  def in_action(body) = "class DeskController < ActionController::Base\n  def show\n    #{body}\n  end\nend"

  def test_an_action_that_puts_another_object_in_place
    env = "\"action_dispatch.cookies\""
    assert_withheld(JAR, *[
      "request.headers[#{env}] = {}", "request.add_header(#{env}, \"a\")", "request.env.merge!(#{env} => {})", "self.request = Loud.new", "@_request = Loud.new",
      "set_request!(Loud.new)", "request.define_singleton_method(:cookie_jar) { {} }", "def request.cookie_jar = {}"
    ].map { in_action(_1) })
    assert_withheld("ActionController::Instrumentation#send_file", in_action("self.response = Loud.new"))
    assert_withheld("Rails::Application#key_generator", in_action("Rails.application.instance_variable_get(:@key_generators)[\"z\"] = Loud.new"),
                    in_action("Rails.application.method(:instance_variable_set).call(:@key_generators, {})"),
                    in_action("name = :@key_generators\n    Rails.application.instance_variable_set(name, {})"))
  end

  # Ruby hands keywords to a method that takes none as its first argument.
  def test_keywords_name_a_mailers_action
    assert_withheld(MAIL, "def read(mailer) = mailer.process(a: 1)", "def read(mailer) = mailer.process(**{ a: 1 })", "def read(mailer) = mailer.public_send(:process, :sent)",
                    "class Late < ActionMailer::Base\n  alias go process\n  def process(name = :sent) = go(name)\n  def read = process\nend",
                    "class Late < ActionMailer::Base\n  prepend(Module.new { def process(name = :sent) = super })\n  def read = process\nend",
                    "class Late < ActionMailer::Base\n  def process(...) = super(...)\n  def read = process\nend")
  end

  # The module that url_helpers gives has no name, so a text that does more
  # than call a helper on it may put another method there.
  def test_a_text_that_may_change_the_module_of_the_route_helpers
    routes = "Shop::Application#routes"
    helpers = "Rails.application.routes.url_helpers"
    assert_kept(routes, "def path(order) = #{helpers}.order_path(order)", "class Page\n  include #{helpers}\nend")
    assert_withheld(routes, "def change = #{helpers}.define_singleton_method(:order_path) { 7 }", "def held = #{helpers}",
                    { "app/models/late.rb" => "1", "config/initializers/routes.rb" => "#{helpers}.extend(Loud)" },
                    "class Shop::Application\n  def routes = 7\nend", "def swap = Rails.application.define_singleton_method(:routes) { 7 }")
  end

  # Two variables keep a controller's view, and helper adds a module to it.
  def test_a_text_that_may_give_a_controller_another_view
    facts = Shop.facts.with(expansions: Shop.facts.expansions.merge("controller_helpers" => [{ "controller" => "CardsController" }]))
    member = "CardsController#helpers"
    gone = ->(text, path = "app/models/late.rb") { found({ path => text }, facts).key?(member) }
    ["def change = CardsController.helper(Loud)", "class CardsController\n  def change = @_helper_proxy = 7\nend", "def change = CardsController._helpers = Loud",
     "def change = CardsController.clear_helpers", "def change = CardsController.instance_variable_set(:@view_context_class, Loud)"].each { |text| assert gone.(text), text }
    # The boot ran the body of the first file and no line of the other.
    ["app/models/order.rb", "app/models/late.rb"].zip([false, true]) { |path, counts| assert_equal counts, gone.("class CardsController\n  helper Loud\nend", path), path }
    ["def mark = CardsController.helpers.mark", "def helpers = CardsController.helpers"].each { |text| refute gone.(text), text }
  end

  # A constant may take a name from any text, before or after its own.
  def test_the_order_of_the_texts_does_not_matter
    texts = ["FIRST = :load\n", "SECOND = FIRST\n", "THIRD = [SECOND]\n", "Object.const_set(name, FIRST)\n", "FOURTH = OTHER\n"]
    found = texts.permutation.map do |order|
      values = Sigfactory::LibraryValues.of(order, ["load"])
      [values.held, values.any]
    end
    assert_equal 1, found.uniq.size
    assert_equal Set["load"], found.first.first[:THIRD]
  end
end
