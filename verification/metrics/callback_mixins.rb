# frozen_string_literal: true

require "test_helper"
require "open3"

class CallbackMixinsTest < Minitest::Test
  def test_mixed_in_defaults
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      cases = %w[include prepend].product(%w[control positional keyword]).to_h do |mode, kind|
        name = mode + kind
        key = kind == "control" ? "other" : "id"
        arg = kind == "keyword" ? "x:" : "x ="
        File.write(File.join(dir, "app/controllers/#{name}_controller.rb"), <<~APP)
          module #{name.capitalize}Hook
            private
            def prepare(#{arg} (params[:#{key}] = [])); end
          end
          class #{name.capitalize}Controller < ActionController::Base
            #{mode} #{name.capitalize}Hook
            before_action :prepare
            def show = params[:id]
          end
        APP
        [name, key == "other"]
      end
      routes = cases.keys.map { |name| "  get '/#{name}/:id', to: '#{name}#show'" }
      File.write(File.join(dir, "config/routes.rb"), ["Rails.application.routes.draw do", *routes, "end"].join("\n"))
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      runner = <<~'CODE'
        require "action_controller"
        require "action_dispatch/testing/test_request"
        ARGV.each do |name|
          require_relative_path = File.expand_path("app/controllers/#{name}_controller.rb")
          require require_relative_path
          instance = Object.const_get("#{name.capitalize}Controller").new
          request = ActionDispatch::TestRequest.create
          request.path_parameters = { id: "7" }
          instance.set_request!(request)
          instance.set_response!(ActionDispatch::Response.new)
          instance.action_name = "show"
          value = instance.run_callbacks(:process_action) { instance.show }
          puts "#{name}=#{value.class}"
        end
      CODE
      stdout, stderr, result = Bundler.with_unbundled_env do
        Open3.capture3(RbConfig.ruby, "-e", runner, *cases.keys, chdir: dir)
      end
      assert result.success?, stderr
      cases.each do |name, safe|
        text = File.read(File.join(dir, "sig/sigfactory/#{name}_controller.rbs"))
        puts [name, text.lines.grep(/def show:/).first&.strip].join(" | ")
        assert_includes stdout.lines.map(&:strip), "#{name}=#{safe ? 'String' : 'Array'}"
        assert_equal safe, text.include?("RouteParameters")
        assert_match(/def show: .*-> #{safe ? '::String' : 'untyped'}$/, text)
      end
    end
  end
end
