# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Whatever bytes a file holds, its text is one that a pattern can read.
class InputsTextTest < Minitest::Test
  def text(bytes)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "order.rb")
      File.binwrite(path, bytes)
      Sigfactory::Inputs.text(path)
    end
  end

  def test_a_valid_text_stays_as_it_is
    ["", "# caf\u00E9\n", "# encoding: ascii-8bit\nA = \"caf\u00E9\"\n"].each { assert_equal _1, text(_1) }
  end

  def test_a_byte_that_is_no_character_is_one_replacement
    assert_equal "# caf\u{FFFD}\r\nA = 1\n", text("# caf\xE9\r\nA = 1\n")
    assert_equal "# encoding: no-such\n# \u{FFFD}\n", text("# encoding: no-such\n# \xFF\n")
  end

  def test_a_text_in_the_encoding_it_names_is_read_so
    assert_equal "# encoding: utf-8\nA = \"caf\u00E9\"\n", text("# encoding: iso-8859-1\nA = \"caf\xE9\"\n")
    # The second byte of this character is a backslash.
    assert_equal "#!/usr/bin/env ruby\n# -*- coding: utf-8 -*-\nA = \"\u8868\"\n", text("#!/usr/bin/env ruby\n# -*- coding: Shift_JIS -*-\nA = \"\x95\x5C\"\n")
  end
end
