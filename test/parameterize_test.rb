# frozen_string_literal: true

require "test_helper"

class ParameterizeTest < Minitest::Test
  def test_parameterize_depends_on_duplication_and_inflection
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory/string.rbs")
      probe = "app/models/slug_probe.rb"
      Probe.write(dir, probe, <<~SRC)
        class SlugProbe
          def slug = "A B".parameterize(separator: "_", preserve_case: true).upcase
        end
      SRC
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(path, chomp: true).grep(/^  def parameterize:/)
      end
      prefix = "  def parameterize: (?separator: untyped, ?preserve_case: untyped, ?locale: untyped) ?{ (untyped) -> untyped } -> "
      assert_equal [prefix + "::String"], read.call
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      ["text.define_singleton_method(:dup) { self }",
       "ActiveSupport::Inflector.define_singleton_method(:parameterize) { |*args| 7 }"].each do |change|
        Probe.write(dir, "app/models/slug_write.rb", "class SlugWrite\n  def change(text) = #{change}\nend\n")
        assert_equal [prefix + "untyped"], read.call
      end
    end
  end
end
