# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest PATH.
require "test_helper"

class CallbackEmissionTest < Minitest::Test
  def test_default_effects
    definitions = {
      "indirect" => "def prepare(x = read_key); end; def read_key = params[:id]",
      "control" => "def prepare; params[:other] = []; end",
      "direct" => "def prepare; params[:id] = []; end",
      "keyword" => "def prepare(x: (params[:id] = [])); end",
      "positional" => "def prepare(x = (params[:id] = [])); end"
    }

    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      routes = definitions.map do |name, definition|
        File.write(File.join(dir, "app/controllers/#{name}_controller.rb"), <<~APP)
          class #{name.capitalize}Controller < ActionController::Base
            before_action :prepare
            def index = nil
            def show = #{name == "indirect" ? "read_key" : "params[:id]"}
            private
            #{definition}
          end
        APP
        route = "  get '/#{name}/:id', to: '#{name}#show'"
        route << "\n  get '/indirect', to: 'indirect#index'" if name == "indirect"
        route
      end
      File.write(File.join(dir, "config/routes.rb"), ["Rails.application.routes.draw do", *routes, "end"].join("\n"))
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      results = definitions.keys.to_h do |name|
        text = File.read(File.join(dir, "sig/sigfactory/#{name}_controller.rbs"))
        puts [name, *text.lines.grep(/def (params|show|read_key):/).map(&:strip)].join(" | ")
        [name, [text.include?("RouteParameters"), text.match?(/def (?:show|read_key): .*-> ::String$/)]]
      end
      assert_equal definitions.keys.to_h { |name| [name, [name == "control"] * 2] }, results
    end
  end
end
