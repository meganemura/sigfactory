# frozen_string_literal: true

# From the checkout under test: bundle exec ruby -Itest PATH
require "test_helper"
require "open3"
class DefaultSend < Minitest::Test
  def test_default
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = File.join(root,"config/application.rb")
      File.write(path,File.read(path).sub(/^    config\.to_prepare do\n.*?^    end\n/m, ""))
      File.open(File.join(root,"config/sigfactory.rb"),"a"){|f| f.puts "\nSigfactory.infer_types = true" }
      Probe.write(root,"app/models/sent_note.rb",<<~'SRC')
        class SentNote
          def self.has_note(name)
            class_eval "def #{name} = 1"
          end
          has_note :body
          def go = pass(:const_get, :title)
          def title = "t"
          def label = title
          private
          def pass(name, value, extra = (name = %w[has note].join("_").to_sym))
            self.class.public_send(name, value)
          end
        end
      SRC
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",'require "./config/environment"; n=SentNote.new; p n.label; n.go; p n.label',chdir:root) }
      assert ok.success?,err
      assert_equal ['"t"', "1"], out.lines.last(2).map(&:strip)
      code,msg,log=Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+log
      lines = File.readlines(File.join(root, "sig/sigfactory/sent_note.rbs")).grep(/def (?:label|title):/)
      assert_equal 2, lines.size
      assert lines.all? { _1.strip.end_with?("-> untyped") }, lines.join
    end
  end
end
