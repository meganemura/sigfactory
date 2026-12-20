# frozen_string_literal: true

require "minitest/autorun"
require_relative "dispatch_audit"
require_relative "core_probe"

class DispatchAuditTest < Minitest::Test
  Audit = VerifiedChanges::DispatchAudit

  def test_synthetic_traces_and_lean
    traces = Audit.probe(RbConfig.ruby, RUBY_VERSION)
    assert_equal %w[1 2 4 5], traces[:punctuationEnd]
    assert_equal %w[3 3 4 5], traces[:regexpWrapper]
    Audit.check(traces)
    # The original definition is still present, but shadowed.
    traces[:regexpWrapper][-1] = "9,5"
    failure = assert_raises(RuntimeError) { Audit.check(traces) }
    assert_includes failure.message, "false"
  end

  def test_title_input_is_not_proven
    t = +"plain"
    def t.strip = self
    assert_same t, t.to_s
    assert_equal [9], CoreProbe.chain(t.to_s, :strip)
    assert_raises(RuntimeError) { CoreProbe.exercise(t, false, false) }
    other = Object.new
    def other.to_s = "plain"
    assert_equal [9], CoreProbe.chain(other, :to_s)
  end

  def test_same_owner_redefinition
    code = <<~'RUBY'
      require "core_probe"
      String.class_eval { def strip = self }
      abort unless CoreProbe.chain("abc", :strip) == [9]
    RUBY
    assert system(RbConfig.ruby, "--disable-gems", "-I", __dir__, "-e", code)
  end

  def test_static_shadowing
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      file = "#{root}/app/definitions.rb"
      source = <<~'CODE'
        module UsernameAttribute
          VALID_USERNAME = /abc/
        end
        class Username
          include UsernameAttribute
          def self.username_regex_s = VALID_USERNAME.to_s.gsub(/x/, "")
          def self.username_regex_html = VALID_USERNAME.to_s.gsub(/x/, "")
        end
        class Story
          def title=(t)
            t.to_s.strip.gsub(/x/, "")
          end
        end
      CODE
      File.write(file, source)
      assert_equal 1, Audit.audit_source(root).first
      ["class String; def strip = self; end", "using Helpers", "VALID_USERNAME = /other/",
       "Regexp.prepend(Custom)", "class Username; end"].each do |edit|
        File.write(file, source + edit)
        assert_raises(Audit::Unsupported) { Audit.audit_source(root) }
      end
    end
  end
end
