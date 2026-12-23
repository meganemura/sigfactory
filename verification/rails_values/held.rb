# frozen_string_literal: true

# What `cookies`, `send_file`, `mail`, `key_generator`, `message_verifier` and
# `ActionCable.server` give in a booted Rails, against the class a contract
# would write. Each row runs in a context of its own. The rows of the second
# part replace the value in plain sight: a class there is wrong, so a
# contract has to see each of these texts.
#
#   BUNDLE_GEMFILE= RAILS_ENV=test bin/rails runner held.rb    # in a booted copy of the shop
require "action_mailer"
require "action_controller/test_case"
begin
  require "action_cable"
  require "action_cable/connection/test_case"
rescue LoadError
  warn "no Action Cable here"
end
JAR = "ActionDispatch::Cookies::CookieJar"
$rows = []
def row(kind, name, stated)
  given = begin
    yield
  rescue StandardError, NotImplementedError => error
    "#{error.class}: #{error.message.lines.first.strip[0, 70]}"
  end
  given = given.fetch(0) if given.is_a?(Array) && given.size == 1
  klass = Object.const_get(stated)
  fits = given.is_a?(klass)
  said = given.is_a?(String) && !fits ? given : given.class.name
  say = if fits then kind == :kept ? "right" : "same" else kind == :kept ? (given.is_a?(String) && given.match?(/\A\w+(::\w+)*Error|\AAbstract|\AActionC.*:/) ? "raises" : "WRONG") : "other" end
  $rows << [kind, say]
  puts format("%-8s %-7s %-52s %s", kind, say, name, said)
end

FILE = __FILE__
def page(above = ActionController::Base, env = {}, name: :go, &body)
  got = []
  klass = Class.new(above) do
    def self.name = "HeldController"
    class_exec(got, &body)
  end
  request = ActionDispatch::Request.new(Rack::MockRequest.env_for("http://example.com/", { "HTTP_COOKIE" => "a=1; b=2" }.merge(Rails.application.env_config, env)))
  klass.dispatch(name, request, klass.make_response!(request))
  got.fetch(0)
end
# A controller whose action keeps the value of the text.
ask = lambda do |text, above = ActionController::Base, env = {}, setup = ""|
  page(above, env) do |got|
    define_method(:keep) { |value| got << value }
    class_eval("private :keep\n#{setup}\npublic def go\n keep((#{text}))\n head(:ok) unless performed?\nend")
  end
end
live = Class.new(ActionController::Base) { include ActionController::Live }
api_cookies = Class.new(ActionController::API) { include ActionController::Cookies }
row(:kept, "cookies", JAR) { ask.("cookies") }
row(:kept, "cookies, in a Live controller", JAR) { page(live) { |got| define_method(:go) { got << cookies; response.stream.close } } }
row(:kept, "cookies, in an API with the module", JAR) { ask.("cookies", api_cookies) }
row(:kept, "cookies, in an API", JAR) { ask.("cookies", ActionController::API) }
row(:kept, "cookies, a request with no Rails env", JAR) { Class.new(ActionController::Base).new.tap { _1.request = ActionDispatch::Request.new({}) }.send(:cookies) }
row(:kept, "cookies, null session", JAR) { ask.("cookies", ActionController::Base, { "REQUEST_METHOD" => "POST" }, "self.allow_forgery_protection = true\nprotect_from_forgery with: :null_session") }
row(:kept, "cookies, in a view", JAR) { ask.("view_context.cookies") }
row(:kept, "cookies, by the renderer", JAR) { ApplicationController.renderer.tap { |one| break Class.new(ActionController::Base).tap { |k| k.class_eval("def self.name = 'Held'") }.new.tap { _1.request = ActionDispatch::Request.new(one.defaults.transform_keys(&:to_s)) }.send(:cookies) } }
row(:kept, "cookies, in a controller test", JAR) do
  kept = nil
  klass = Class.new(ActionController::Base) do
    def self.name = "HeldController"
    define_method(:go) { kept = cookies; head(:ok) }
  end
  test = Class.new(ActionController::TestCase) { tests klass; def self.name = "HeldTest" }.new("x")
  routes = ActionDispatch::Routing::RouteSet.new.tap { |set| set.draw { get "go", to: "held#go" } }
  test.setup_controller_request_and_response
  test.instance_variable_set(:@routes, routes)
  test.cookies[:a] = 1
  test.get(:go)
  kept
end
{ "permanent" => "Permanent", "signed" => "SignedKeyRotating", "encrypted" => "EncryptedKeyRotating" }.each do |name, jar|
  stated = "ActionDispatch::Cookies::#{jar}CookieJar"
  row(:kept, "cookies.#{name}", stated) { ask.("cookies.#{name}") }
  row(:kept, "cookies.permanent.#{name}", stated) { ask.("cookies.permanent.#{name}") }
  row(:kept, "cookies.#{name}, null session", stated) { ask.("cookies.#{name}", ActionController::Base, { "REQUEST_METHOD" => "POST" }, "self.allow_forgery_protection = true\nprotect_from_forgery with: :null_session") }
  row(:kept, "cookies.#{name}, after commit!", stated) { ask.("request.commit_cookie_jar!; cookies.#{name}") }
end
{
  "the request's" => "", "a symbol written" => "cookies[:c] = 1; ", "a permanent symbol" => "cookies.permanent[:c] = 1; ", "signed" => "cookies.signed[:c] = 1; ", "update" => "cookies.update(c: 1, 2 => 3); ",
  "a number" => "cookies[4] = 1; ", "nil" => "cookies[nil] = 1; ", "update_cookies_from_jar" => "cookies.update_cookies_from_jar; "
}.each do |name, text|
  row(:kept, "each cookie's name, #{name}", "String") { ask.("#{text}cookies.each.map(&:first).find { !_1.is_a?(String) } || \"all\"") }
end
row(:kept, "send_file", "ActionDispatch::Response::FileBody") { ask.("send_file(FILE)") }
row(:kept, "send_file, with options", "ActionDispatch::Response::FileBody") { ask.("send_file(FILE, type: \"text/plain\", disposition: \"inline\", status: 206, filename: \"a\")") }
row(:kept, "send_file, x_sendfile", "ActionDispatch::Response::FileBody") { ask.("send_file(FILE)", ActionController::Base, { "HTTP_X_SENDFILE_TYPE" => "X-Accel-Redirect" }) }
row(:kept, "send_file, Live", "ActionDispatch::Response::FileBody") { page(live) { |got| define_method(:go) { got << send_file(FILE) } } }
row(:kept, "send_file, API", "ActionDispatch::Response::FileBody") { ask.("send_file(FILE)", ActionController::API) }
row(:kept, "send_file, no such file", "ActionDispatch::Response::FileBody") { ask.("send_file(\"/nowhere\")") }
row(:kept, "send_file, after head", "ActionDispatch::Response::FileBody") { ask.("head(:ok); send_file(FILE)") }
row(:kept, "send_file, twice", "ActionDispatch::Response::FileBody") { ask.("send_file(FILE); send_file(FILE)") }
row(:kept, "send_file, a subscriber", "ActionDispatch::Response::FileBody") { ActiveSupport::Notifications.subscribed(->(*) { 1 }, "send_file.action_controller") { ask.("send_file(FILE)") } }
row(:kept, "send_file, a Pathname", "ActionDispatch::Response::FileBody") { ask.("send_file(Pathname(FILE))") }
app = Rails.application
row(:kept, "key_generator", "ActiveSupport::CachingKeyGenerator") { app.key_generator }
row(:kept, "key_generator, another secret", "ActiveSupport::CachingKeyGenerator") { app.key_generator("b" * 32) }
row(:kept, "generate_key", "String") { app.key_generator.generate_key("a") }
row(:kept, "generate_key, a size", "String") { app.key_generator.generate_key("a", 16) }
row(:kept, "generate_key, nil", "String") { app.key_generator.generate_key(nil) }
row(:kept, "generate_key, size 0", "String") { app.key_generator.generate_key("a", 0) }
row(:kept, "message_verifier", "ActiveSupport::MessageVerifier") { app.message_verifier("a") }
row(:kept, "message_verifier, a symbol", "ActiveSupport::MessageVerifier") { app.message_verifier(:b) }
row(:kept, "message_verifier, nil", "ActiveSupport::MessageVerifier") { app.message_verifier(nil) }
fresh = -> { ActiveSupport::MessageVerifiers.new { |salt| salt * 32 } }
row(:kept, "verifiers, two rotations", "ActiveSupport::MessageVerifier") { fresh.call.rotate(digest: "SHA256").rotate(digest: "SHA1")[:a] }
row(:kept, "verifiers, a block that gives nil", "ActiveSupport::MessageVerifier") { fresh.call.rotate { nil }.rotate(digest: "SHA1")[:a] }
row(:kept, "verifiers, transitional", "ActiveSupport::MessageVerifier") { fresh.call.rotate(digest: "SHA256").rotate(digest: "SHA1").tap { _1.transitional = true }[:a] }
if defined?(ActionCable::Server::Base)
  row(:kept, "ActionCable.server", "ActionCable::Server::Base") { ActionCable.server }
  row(:kept, "remote_connections", "ActionCable::RemoteConnections") { ActionCable.server.remote_connections }
  row(:kept, "remote_connections.where({})", "ActionCable::RemoteConnections::RemoteConnection") do
    ActionCable.server.config.connection_class = -> { Class.new(ActionCable::Connection::Base) }
    ActionCable.server.remote_connections.where({})
  end
  row(:kept, "cookies, of a connection in a test", JAR) do
    klass = Class.new(ActionCable::Connection::Base) { attr_reader :kept; def connect = @kept = cookies }
    test = Class.new(ActionCable::Connection::TestCase) { tests klass; def self.name = "HeldConnectionTest" }.new("x")
    test.connect.kept
  end
end

# A mailer's `process` and the calls that reach it.
mailer = lambda do |setup, call|
  $went = []
  klass = Class.new(ActionMailer::Base) do
    def self.name = "HeldMailer"
    define_method(:welcome) { |*| $went << :welcome; mail(to: "a@example.com", body: "a") }
    class_eval(setup)
  end
  one = klass.new
  # The body starts with the notification, whatever the name is.
  ActiveSupport::Notifications.subscribed(->(*) { $went << :body }, "process.action_mailer") { one.instance_eval(call) }
  $went.any?
rescue ArgumentError
  $went.any?
rescue AbstractController::ActionNotFound, NoMethodError
  true
end
puts
CALLS = ["process", "process()", "process(*[])", "process(*[:welcome])", "process(&nil)", "process(&:a)", "process { 1 }", "process(**{})", "process(**{ a: 1 })", "process(a: 1)", "process(:welcome)", "send(:process)", "public_send(:process, :welcome)", "method(:process).call", "[:welcome].each(&method(:process))"].freeze
SETUPS = {
  "no def of its own" => "", "a default, super" => "def process(name = :welcome, *all) = super", "a default, super(name)" => "def process(name = :welcome) = super(name)",
  "takes all, super" => "def process(*) = super", "takes all, super(:welcome)" => "def process(*) = super(:welcome)", "forwards" => "def process(...) = super(...)", "by a module" => "include(Module.new { def process(name = :welcome) = super })",
  "by prepend" => "prepend(Module.new { def process(name = :welcome) = super })", "an alias" => "alias go process\ndef process(name = :welcome) = go(name)"
}.freeze
SETUPS.each do |name, setup|
  went = CALLS.select { |call| mailer.(setup, call) }
  puts "mailer   #{name.ljust(26)} runs the body: #{went.join(" | ")}"
end

puts
# In plain sight. Each has to take the type away.
env = "\"action_dispatch.cookies\""
{
  "request.cookie_jar =" => "request.cookie_jar = { a: 1 }", "request.set_header" => "request.set_header(#{env}, { a: 1 })", "request.env[]=" => "request.env[#{env}] = { a: 1 }", "request.headers[]=" => "request.headers[#{env}] = { a: 1 }",
  "request.add_header" => "request.set_header(#{env}, nil); request.add_header(#{env}, \"a\"); request.add_header(#{env}, \"b\")", "request.env.merge!" => "request.env.merge!(#{env} => { a: 1 })", "env by a symbol, which nothing reads" => "request.env.merge!(\"action_dispatch.cookies\": { a: 1 })",
  "self.request =" => "self.request = Struct.new(:cookie_jar).new({ a: 1 })", "@_request =" => "@_request = Struct.new(:cookie_jar).new({ a: 1 })", "set_request!" => "set_request!(Struct.new(:cookie_jar, :controller_instance).new({ a: 1 }))",
  "define_singleton_method" => "request.define_singleton_method(:cookie_jar) { { a: 1 } }", "instance_variable_set, signed" => "cookies.instance_variable_set(:@signed, { a: 1 })"
}.each do |name, text|
  row(:replaced, name, JAR) { ask.("#{text}; #{name.include?("signed") ? "cookies.signed" : "cookies"}") }
end
row(:replaced, "a name that is no String, from the hash each gives", "String") { ask.("cookies.each { }[:c] = 1; cookies.each.map(&:first).find { !_1.is_a?(String) } || \"all\"") }
row(:replaced, "self.response =", "ActionDispatch::Response::FileBody") { ask.("self.response = Class.new(ActionDispatch::Response) { def send_file(path) = path.to_sym }.new; send_file(FILE)") }
row(:replaced, "message_verifiers[]=", "ActiveSupport::MessageVerifier") { app.message_verifiers["own"] = Object.new; app.message_verifier("own") }
row(:replaced, "@key_generators", "ActiveSupport::CachingKeyGenerator") { app.instance_variable_get(:@key_generators)["z"] = Object.new; app.key_generator("z") }
if defined?(ActionCable::Server::Base)
  row(:replaced, "ActionCable's @server", "ActionCable::Server::Base") { ActionCable.instance_variable_set(:@server, Object.new); ActionCable.server }
end
puts $rows.tally.map { |(kind, say), count| "#{kind} #{say} #{count}" }.join(", ")
