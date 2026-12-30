# frozen_string_literal: true

require "test_helper"

# What super in the initialize of a class below a `Struct.new` may be given.
# Ruby raises on each line that stays refused but one: the def in the block of
# `Struct.new` is right, and its form is not read.
class StructInitializersTest < Minitest::Test
  FILES = {
    "app/models/sticker.rb" => <<~RUBY,
      class Sticker
        class Image < Struct.new(:path, :width, :height)
          def initialize(name:, width:, height:)
            super "stickers/\#{name}", width, height
          end
        end

        class Label < ::Struct.new(:text, :color)
          def initialize(text)
            super(text)
          end
        end

        class Wide < Struct.new(:path, :width)
          def initialize(name)
            super name,
                  1,
                  2
          end
        end
      end
    RUBY
    "app/models/keyed.rb" => <<~RUBY,
      class Keyed < Struct.new(:path, keyword_init: true)
        def initialize(path)
          super(path)
        end
      end
    RUBY
    "app/models/mixed.rb" => <<~RUBY,
      class Mixed < Struct.new(:path)
        include Quiet

        def initialize(path)
          super(path)
        end
      end
    RUBY
    "app/models/quiet.rb" => <<~RUBY,
      module Quiet
        def initialize = super()
      end
    RUBY
    "app/models/blocked.rb" => <<~RUBY,
      class Blocked < Struct.new(:path) { def initialize = super("a") }
        def initialize(path)
          super(path)
        end
      end
    RUBY
    "app/models/bare.rb" => <<~RUBY
      class Bare
        def initialize(path)
          super(path)
        end
      end
    RUBY
  }.freeze

  def test_super_gives_a_struct_a_value_for_each_member_and_no_more
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each { |path, text| File.write(File.join(dir, path), text) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *FILES.keys)
      said = out.lines.filter_map { _1[%r{models/(\w+\.rb:\d+):.*Unexpected positional argument}, 1] }
      assert_equal %w[bare.rb:3 blocked.rb:1 blocked.rb:3 keyed.rb:3 mixed.rb:5 sticker.rb:16 sticker.rb:17 sticker.rb:18], said.sort, out + err
    end
  end
end
