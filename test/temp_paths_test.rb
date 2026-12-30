# frozen_string_literal: true

require "test_helper"

# The path of a Tempfile, which is there until its file is deleted.
class TempPathsTest < Minitest::Test
  # The read is written as «file.path».
  def given?(text)
    at = text.index("«") or raise "no place"
    line, column = text[0...at].count("\n") + 1, at - (text[0...at].rindex("\n") || -1) - 1
    Sigfactory::TempPaths.edits(Prism.parse(text.delete("«»")).value).any? do |place|
      row, from = place
      piece = Sigfactory::FilteredLists.replacement(place)
      [row, from, piece] == [line, column, "(file.path||::Kernel.raise)"]
    end
  end

  def test_a_new_file_has_a_path
    ["file = Tempfile.new\nputs «file.path»\n", "file = ::Tempfile.new([\"a\", \".csv\"])\nfile.write(text)\nfile.close\nFile.size(«file.path»)\n",
     "file = Tempfile.new\nputs «file.path»\nfile.unlink\n", "def a\n  file = Tempfile.new\n  read(«file.path»)\nensure\n  file&.close!\nend\n",
     "Tempfile.open(\"a\") do |file|\n  file.puts 1\n  read(«file.path»)\nend\n", "file = Tempfile.open(\"a\")\nIO.copy_stream(io, file)\nread(«file.path»)\n",
     "list.each do |one|\n  file = Tempfile.new\n  file << one\n  read(«file.path»)\n  file.close(true)\nend\n", "file = Tempfile.new\nlist.each { |one| file.puts one }\nread(«file.path»)\nsend_file(file)\n",
     "file = Tempfile.new\nlist.each { read(«file.path») }\nfile.unlink\n"].each { assert given?(_1), _1 }
  end

  def test_where_the_file_may_be_deleted_the_finding_stays
    ["file = Tempfile.new\nfile.unlink\nputs «file.path»\n", "file = Tempfile.new\nfile.close(true)\nputs «file.path»\n", "file = Tempfile.new\nfile.close!\nputs «file.path»\n", "file = Tempfile.new\nfile&.delete\nputs «file.path»\n",
     "file = Tempfile.new\nclean(file)\nputs «file.path»\n", "file = Tempfile.new\nother = file\nother.unlink\nputs «file.path»\n", "file = Tempfile.new\nlist.each do\n  read(«file.path»)\n  file.unlink\nend\n",
     "file = Tempfile.new\nwhile go\n  read(«file.path»)\n  file.close!\nend\n", "file = Tempfile.new\nfile = other if other\nputs «file.path»\n", "file = other\nputs «file.path»\n", "def a(file) = puts(«file.path»)\n",
     "file = Tempfile.new\ndone = -> { file.unlink }\ndone.call\nputs «file.path»\n", "file = Tempfile.new\nfile.public_send(name)\nputs «file.path»\n", "Tempfile.open(\"a\") { |io, file| puts «file.path» }\n", "file = Upload.new\nTempfile\nputs «file.path»\n",
     "file = Tempfile.new\ndef a = puts(«file.path»)\n", "file ||= Tempfile.new\nputs «file.path»\n"].each { refute given?(_1), _1 }
  end

  def test_check_keeps_a_misspelled_call_and_a_deleted_file
    good = ["file = Tempfile.new(\"a\")\n  file.write(\"a\")\n  file.close\n  File.size(file.path) + file.path.size", "file = Tempfile.new(\"a\")\n  system(\"ls\", file.path)\nensure\n  file&.unlink"]
    bad = ["file = Tempfile.new(\"a\")\n  file.path.upcsae", "file = Tempfile.new(\"a\")\n  Integer.sqrt(file.path)", "file = Tempfile.new(\"a\")\n  file.unlink\n  File.size(file.path)", "file = Tempfile.new(\"a\")\n  file.pth"]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = [*good, *bad].each_with_index.map { |body, at| "def m#{at}\n  #{body}\nend\n" }
      starts = defs.each_with_object([3]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "require \"tempfile\"\nclass Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal [2, 3, 4, 5], out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq, out + err
    end
  end
end
