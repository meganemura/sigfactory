# frozen_string_literal: true

# With grape 2.3.0 and dependencies installed alongside the Shop gems,
# run from the checkout under test with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"

class GrapeScope < Minitest::Test
  SOURCE = <<~'SRC'
    class PublicApi < Grape::API
      params do
        requires :id, type: Integer
      end
      get :show do
        params[:id]
      end
    end
    class Local
      def params = yield
      def observe
        params do
          self.class.name
        end
      end
    end
  SRC

  def test_scope
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root, "Gemfile"), "a") { |f| f.puts "\ngem 'grape', '2.3.0'" }
      path = "app/models/public_api.rb"
      Probe.write(root, path, SOURCE)
      script = <<~SRC
        require_relative "config/environment"
        Rails.application.eager_load!
        p [Rack::MockRequest.new(PublicApi).get("/show?id=1").status, Local.new.observe]
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [200, "Local"].inspect, out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      facts = Sigfactory::Facts.load(File.join(root, Sigfactory::Workspace::FACTS))
      known = Sigfactory::Signatures.known(facts, Shop.declarations, Shop.outlines)
      annotated = Sigfactory::Implements.annotate(SOURCE, *known, path)
      p annotated.lines.grep(/params do/)
      refute_match(/params do # @type self: ::Grape::/, annotated.split("class Local").last)
    end
  end
end
