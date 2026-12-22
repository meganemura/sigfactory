# frozen_string_literal: true

# With grape 2.3.0 and dependencies installed alongside the Shop gems,
# run from the checkout under test with bundle exec ruby -Itest PATH.
# Set ENABLE_PARAMS=1 for the opt-in path on revisions that support it.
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
      def local_label = self.class.name
      def observe
        params do
          local_label
        end
      end
    end
  SRC

  SAME_LINE = <<~'SRC'
    class PublicApi < Grape::API
      def self.local_label = name
      def self.wrap = yield
      get(:show) { "ok" }; RESULT = wrap do
        local_label
      end
    end
  SRC

  def test_scope = compare(SOURCE, "Local")

  def test_same_line = compare(SAME_LINE, "PublicApi")

  def test_separate_lines = compare(SAME_LINE.sub("; RESULT", "\n  RESULT"), "PublicApi")

  def compare(source, expected)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.grape_params = true" } if ENV["ENABLE_PARAMS"] == "1"
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root, "Gemfile"), "a") { |f| f.puts "\ngem 'grape', '2.3.0'" }
      path = "app/models/public_api.rb"
      Probe.write(root, path, source)
      script = <<~SRC
        require_relative "config/environment"
        Rails.application.eager_load!
        p [Rack::MockRequest.new(PublicApi).get("/show?id=1").status, #{expected == "Local" ? "Local.new.observe" : "PublicApi::RESULT"}]
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [200, expected].inspect, out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      status, out, err = Shop.sigfactory(root, "check")
      assert_includes [0, 1], status, err
      diagnostics = (out + err).lines.select { |line| line.include?(path) }
      p diagnostics
      refute diagnostics.any? { |line| line.include?("local_label") }, diagnostics.join
      facts = Sigfactory::Facts.load(File.join(root, Sigfactory::Workspace::FACTS))
      known = Sigfactory::Signatures.known(facts, Shop.declarations, Shop.outlines)
      annotated = Sigfactory::Implements.annotate(source, *known, path)
      p annotated.lines.grep(/params do|wrap do/)
      refute_match(/(?:params|wrap) do # @type self: ::(?:Grape|Sigfactory)::/, annotated.split("class Local").last)
    end
  end
end
