# Run FORM=early, late and control separately with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"

class ConcernLookup < Minitest::Test
  def test_class_method
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      form = ENV.fetch("FORM","late")
      Probe.write(root,"app/models/stamp.rb", <<~SRC)
        module Stamp
          extend ActiveSupport::Concern
          class_methods do
            def stamp_value = "changed"
          end
        end
      SRC
      Probe.write(root,"app/models/tally.rb", <<~SRC)
        class Tally
          def self.stamp_value = 7
          #{"prepend Stamp" if form == "early"}
          def self.install
            #{"prepend Stamp" if form == "late"}
          end
          def read = Tally.stamp_value
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        p Tally.new.read
        Tally.install
        p Tally.method(:stamp_value).owner
        p Tally.new.read
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?, err
      puts out
      assert_equal form == "early" ? '"changed"' : "7", out.lines[-3].strip
      assert_equal "Stamp::ClassMethods", out.lines[-2].strip unless form == "control"
      assert_equal form == "control" ? "7" : '"changed"', out.lines.last.strip
      code, msg, err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg + err
      rows = File.readlines(File.join(root,"sig/sigfactory/tally.rbs")).grep(/def (self.stamp_value|read):/)
      puts rows
      assert_equal 2, rows.size
      rows.each do |row|
        result = row.split(" -> ").last.strip
        if form == "control"
          assert_equal "::Integer", result
        elsif form == "late"
          assert_includes ["untyped", "::Integer | ::String", "::String | ::Integer"], result
        else
          assert_includes ["untyped", "::String"], result
        end
      end
    end
  end
end
