# frozen_string_literal: true

# Run from the checkout under test with SNAPSHOT set to a fresh directory.
# bundle exec ruby -Itest /path/to/request_alias_replay.rb
# Seven independent Shop boots. Retain all generated signatures for diffing.
require "test_helper"
require "open3"
class RequestAliasReplay < Minitest::Test
  def test_alias
    src = <<~'RUBY'
      class StandardController < ActionController::Base
        alias_method :swap, :request=
        def read_request = request
        def index
          original = request
          begin
            swap(7)
            value = read_request
          ensure
            swap(original)
          end
          head(value == 7 ? :accepted : :ok)
        end
      end
    RUBY
    cases = {
      plain: src.sub("alias_method :swap, :request=", "").sub(/    original = request.*?    head\(.*?\)\n/m, "    head(read_request.is_a?(ActionDispatch::Request) ? :ok : :bad_request)\n"),
      macro: src,
      keyword: src.sub("alias_method :swap, :request=", "alias swap request="),
      inherited: src.sub("  def read_request", "end\nclass ChildController < StandardController\n  def read_request"),
      direct: src.sub("alias_method :swap, :request=", "").gsub(/swap\(([^)]+)\)/, 'self.request = \\1')
    }
    # These two inputs have identical Ruby semantics. A raw-text prefilter
    # must not need a comment to notice the decoded writer name.
    cases[:escaped] = cases.fetch(:inherited).sub(':request=') { ':"reque\x73t="' }
    cases[:commented] = "# request\n" + cases.fetch(:escaped)
    results = cases.map do |key, source|
      split_files = %i[inherited escaped commented].include?(key)
      klass = split_files ? "ChildController" : "StandardController"
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
        config = File.join(dir,"config/application.rb")
        File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
        FileUtils.mkdir_p(File.join(dir,"app/controllers"))
        File.write(File.join(dir,"app/controllers/standard_controller.rb"),source)
        if split_files
          parent, child = source.split("class ChildController")
          File.write(File.join(dir,"app/controllers/standard_controller.rb"),parent)
          File.write(File.join(dir,"app/controllers/child_controller.rb"),"class ChildController"+child)
        end
        script = "require_relative 'config/environment'; p #{klass}.action(:index).call(Rack::MockRequest.env_for('/')).first"
        out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:dir) }
        assert status.success?, err
        assert_equal(key == :plain ? "200" : "202", out.lines.last.strip)
        status,out,err=Shop.sigfactory(dir,"rbs")
        assert_equal 0,status,out+err
        dest=File.join(ENV.fetch("SNAPSHOT"),key.to_s)
        FileUtils.mkdir_p(File.dirname(dest))
        raise if File.exist?(dest)
        FileUtils.cp_r(File.join(dir,"sig/sigfactory"),dest)
        line=File.readlines(File.join(dest,klass.gsub("Controller","_controller").downcase+".rbs")).find{|l|l.include?("def read_request:")}
        puts [key,line.strip].inspect
        $stdout.flush
        line.strip.end_with?(key == :plain ? "-> ::ActionDispatch::Request" : "-> untyped")
      end
    end
    assert results.all?, cases.keys.zip(results).to_h.inspect
  end
end
