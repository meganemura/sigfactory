# frozen_string_literal: true

# Calls of a route helper in a controller test, and what each gives. The
# app, its routes, and its controllers are below, so the file runs with
# Rails alone:
#
#   BUNDLE_GEMFILE=<an app with Rails 8.1>/Gemfile bundle exec ruby verification/controller_test_routes/ways.rb [NAMES]
#
# A row says what `shelf_path(3)` (or the call of the row) gave: a text, as
# the declaration says, another value, or the error.
ENV["RAILS_ENV"] = "test"
require "rails"
require "action_controller/railtie"
require "tmpdir"

class Library < Rails::Application
  config.root = Dir.mktmpdir
  config.eager_load = false
  config.logger = Logger.new(File::NULL)
  config.secret_key_base = "x"
  config.hosts.clear
end

Library.initialize!
DRAWN = proc do
  root to: "shelves#show"
  resources :shelves, only: :show do
    resources :books, only: :show
  end
  direct(:handbook) { "https://example.com/handbook" }
end
Library.routes.draw(&DRAWN)

# A controller takes the helpers of the app when its class is made, so after
# the app is there.
class ShelvesController < ActionController::Base
  def show = head(:ok)
end
class PrivateController < ShelvesController
  private def shelf_path(*) = "/private"
end
class CountingController < ShelvesController
  def shelf_path(*) = 3
end
class LanguageController < ShelvesController
  def default_url_options = { locale: params.fetch(:locale) }
end
class DemandingController < ShelvesController
  def initialize(store) = (@store = store) && super()
end
class BareController < ActionController::Metal
end
class GuessingController < ActionController::Metal
  def method_missing(name, ...) = name.end_with?("_path") ? 3 : super
  def respond_to_missing?(...) = true
end

require "rails/test_help"
require "minitest/spec"
GIVEN = {} # rubocop:disable Style/MutableConstant

# What the call gave, kept under the row's name.
module Seen
  def see(name = self.class.row)
    GIVEN[name] = yield
  rescue ActionController::UrlGenerationError, KeyError, NameError => e
    GIVEN[name] = "raises #{e.class}: #{e.message.lines.first.to_s.strip[0, 70]}"
  end
end

# name => [the class body, the body of its test, the code beside it, the code
# that takes that away, the body of a class below that is run in its place].
# ROW stands for the name of the row's own classes.
CASES = {
  "plain" => ["tests ShelvesController", "see { shelf_path(3) }"],
  "a url" => ["tests ShelvesController", "see { shelf_url(3) }"],
  "a direct route" => ["tests ShelvesController", "see { handbook_url }"],
  "in a setup block" => ["tests ShelvesController\nsetup { see { shelf_path(3) } }", "nil"],
  "in def setup, with no super" => ["tests ShelvesController\ndef setup = see { shelf_path(3) }", "nil"],
  "in a teardown block" => ["tests ShelvesController\nteardown { see { shelf_path(3) } }", "nil"],
  "after a request" => ["tests ShelvesController", "get :show, params: { id: 1 }\nsee { shelf_path(3) }"],
  "a missing id, before a request" => ["tests ShelvesController", "see { shelf_path }"],
  "a missing id, after a request" => ["tests ShelvesController", "get :show, params: { id: 1 }\nsee { shelf_path }"],
  # What a controller test has no name for, and an integration test has.
  "polymorphic_path" => ["tests ShelvesController", "see { polymorphic_path([:root]) }"],
  "main_app" => ["tests ShelvesController", "see { main_app }"],
  "url_for" => ["tests ShelvesController", "see { url_for(controller: \"shelves\", action: \"show\", id: 3) }"],
  # The controller's own answer.
  "a private override" => ["tests PrivateController", "see { shelf_path(3) }"],
  "an override that gives a number" => ["tests CountingController", "see { shelf_path(3) }"],
  "default_url_options that raise before a request" => ["tests LanguageController", "see { shelf_path(3) }"],
  "a controller whose new takes an argument" => ["tests DemandingController", "see { shelf_path(3) }"],
  "a controller with no helpers" => ["tests BareController", "see { shelf_path(3) }"],
  # Before the callback, or without it.
  "before_setup, before super" => ["tests ShelvesController\ndef before_setup\n  see { shelf_path(3) }\n  super\nend", "nil"],
  "before_setup, after super" => ["tests ShelvesController\ndef before_setup\n  super\n  see { shelf_path(3) }\nend", "nil"],
  "before_setup with no super" => ["tests ShelvesController\ndef before_setup = nil", "see { shelf_path(3) }"],
  "setup prepend: true" => ["tests ShelvesController\nsetup(prepend: true) { see { shelf_path(3) } }", "nil"],
  "skip_callback" => ["tests ShelvesController\nskip_callback :setup, :before, :setup_controller_request_and_response", "see { shelf_path(3) }"],
  "a def of the callback" => ["tests ShelvesController\ndef setup_controller_request_and_response = nil", "see { shelf_path(3) }"],
  # Another set of routes.
  "with_routing" => ["tests ShelvesController", "with_routing { |set| set.draw { get \"/x\" => \"shelves#show\", as: :other }\nsee { shelf_path(3) } }"],
  "with_routing on the class" => ["tests ShelvesController\nwith_routing { |set| set.draw { get \"/x\" => \"shelves#show\", as: :other } }", "see { shelf_path(3) }"],
  "the app's routes drawn again in a test" => ["tests ShelvesController", "Rails.application.routes.draw { get \"/x\" => \"shelves#show\", as: :other }\nsee { shelf_path(3) }\nRails.application.routes.draw(&DRAWN)"],
  # What stands above the test or beside it.
  "a def in ActiveSupport::TestCase" => ["tests ShelvesController", "see { shelf_path(3) }", "class ActiveSupport::TestCase; def shelf_path(*) = Pathname(\"/shelf\"); end", "class ActiveSupport::TestCase; remove_method :shelf_path; end"],
  "method_missing in ActiveSupport::TestCase" => ["tests ShelvesController", "see { shelf_path(3) }", "class ActionController::TestCase; def method_missing(name, ...) = name.end_with?(\"_path\") ? 3 : super; end", "class ActionController::TestCase; remove_method :method_missing; end"],
  "a setup in ActionController::TestCase" => ["tests ShelvesController", "see { shelf_path(3) }", "class ActionController::TestCase; def setup = @controller = nil; end", "class ActionController::TestCase; remove_method :setup; end"],
  "a module whose included block says tests" => ["tests ShelvesController\ninclude Bare", "see { shelf_path(3) }", "module Bare; extend ActiveSupport::Concern; included { tests BareController }; end"],
  "a module that writes @controller" => ["tests ShelvesController\ninclude Other", "use_other\nsee { shelf_path(3) }", "module Other; def use_other = @controller = BareController.new; end"],
  "a helper that takes the test" => ["tests ShelvesController", "Swap.new(self).call\nsee { shelf_path(3) }", "class Swap; def initialize(test) = @test = test; def call = @test.instance_variable_set(:@controller, BareController.new); end"],
  # A class below takes the declaration too. The first has a controller of
  # its own, and the name of the second names none.
  "a class below with another controller" => ["tests ShelvesController", "nil", nil, nil, "tests BareController"],
  "a class below a test named after its controller" => ["", "nil", "ROWController = Class.new(ShelvesController)", nil, ""],
  # Not asked by the second text of the rule.
  "an accessor of @controller" => ["tests ShelvesController\nattr_accessor :controller\nsetup { self.controller = CountingController.new }", "see { shelf_path(3) }"],
  "a stand-in written under a computed name" => ["tests ShelvesController\nsetup { { controller: CountingController.new }.each { |k, v| instance_variable_set(\"@\#{k}\", v) } }", "see { shelf_path(3) }"],
  "let of the name" => ["extend Minitest::Spec::DSL\ntests ShelvesController\nlet(:shelf_path) { 3 }", "see { shelf_path }"],
  "a def at the top of a file" => ["tests ShelvesController", "see { shelf_path(3) }", "class Object; private def shelf_path(*) = 3; end", "class Object; remove_method :shelf_path; end"],
  "a def on the test object" => ["tests ShelvesController", "Stub.on(self)\nsee { shelf_path(3) }", "module Stub; def self.on(test) = test.define_singleton_method(:shelf_path) { |*| 3 }; end"],
  "a hook that runs before the callback" => ["tests ShelvesController\ninclude Hooked\ndef setup_fixtures = see { shelf_path(3) }", "nil", "module Hooked; def before_setup = [setup_fixtures, super]; end"],
  "a method_missing of the controller" => ["tests GuessingController", "see { shelf_path(3) }"],
  "a local variable of the name" => ["tests ShelvesController", "shelf_path = 3\nsee { shelf_path }"]
}.freeze

pattern = Regexp.new(ARGV.fetch(0, ""))
CASES.each_with_index do |(name, (head, body, above, after, below)), index|
  next unless name.match?(pattern)

  row = "Row#{index}"
  Object.class_eval(above.gsub("ROW", row)) if above
  Object.class_eval(<<~TEXT, __FILE__, __LINE__ + 1)
    class #{row}Test < ActionController::TestCase
      include Seen
      def self.row = #{name.inspect}
      #{head}
      def test_it
        assert true
        #{body}
      end
    end
  TEXT
  if below
    Object.class_eval(<<~TEXT, __FILE__, __LINE__ + 1)
      class #{row}BelowTest < #{row}Test
        #{below}
        def test_it
          assert true
          see { shelf_path(3) }
        end
      end
    TEXT
  end
  result = Object.const_get("#{row}#{"Below" if below}Test").new("test_it").run
  Object.class_eval(after) if after
  value = GIVEN.fetch(name) { "no value: #{result.failures.first&.message.to_s.lines.first(2).join(" ").strip[0, 110]}" }
  verdict = value.is_a?(String) && !value.start_with?("raises", "no value") ? "TEXT " : "OTHER"
  puts "#{verdict} #{name}: #{value.inspect[0, 130]}"
end
$stdout.flush
# The tests ran above, so the runner of the process has nothing to run.
exit!(0)
