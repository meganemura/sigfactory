# frozen_string_literal: true

# Asks FrameWrites alone about each form of frames_cases.rb: Ruby says whether the def's local is
# written, and the rule whether it counts the def. Run with `ruby -I<checkout>/lib frames.rb`.
require "sigfactory/doubts/frame_writes"
load File.join(__dir__, "frames_cases.rb")
CASES.each do |name, text, call|
  ran = IO.popen(["ruby", "-e", "#{text}\nprint((#{call}).inspect) rescue print($!.class)"], err: File::NULL, &:read)
  place = Sigfactory::FrameWrites.anywhere({ "a.rb" => text })
  line = text.lines.index { _1.include?("def get") } + 1
  counted = Sigfactory::FrameWrites.scan(text, place).defs.key?(line)
  puts "#{ran == "\"s\"" && !counted ? "MISSED" : "right "}  #{ran}, #{counted ? "counted" : "not counted"}#{", blocks" if place&.blocks}  #{name}"
end
