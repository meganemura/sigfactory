# frozen_string_literal: true

require "open3"

# Lean enumerates ordinary results and breaks. Ruby also checks explicit next.
model = File.read(File.join(__dir__, "Fold.lean")) + <<~LEAN
  open ArrayPredicate
  def inputs : Nat → List (List Step)
    | 0 => [[]]
    | n + 1 =>
      let values : List Value := [.absent, .no, .yes, .other]
      (values.map Step.give ++ values.map Step.escape).flatMap fun s =>
        (inputs n).map (s :: ·)

  def tag : Value → String
    | .absent => "nil"
    | .no => "false"
    | .yes => "true"
    | .other => "other"

  #eval show IO Unit from do
    for stop in [true, false] do
      for n in [0:4] do
        for xs in inputs n do
          let result := run stop xs
          IO.println (tag result.1 ++ " " ++ toString result.2)
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: model, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
expected = log.lines.map(&:strip)
steps = %i[give escape].product([nil, false, true, :other])
count = 0
skipped = 0
%i[any? all?].each do |method|
  (0..3).each do |size|
    steps.repeated_permutation(size) do |xs|
      row = expected.fetch(count)
      [false, true].each do |use_next|
        visits = 0
        result = xs.public_send(method) do |kind, value|
          visits += 1
          break value if kind == :escape
          next value if use_next

          value
        end
        actual = "#{result.inspect.delete_prefix(":")} #{visits}"
        abort "#{method} #{xs.inspect} expected #{row}, got #{actual}" unless actual == row
      end
      unsafe = xs.any? { |kind, value| kind == :escape && [nil, :other].include?(value) }
      skipped += 1 if unsafe && %w[true false].include?(row.split.first)
      count += 1
    end
  end
end
abort log unless count == 1170 && count == expected.size
puts "#{count} plans matched on result and visits with both ordinary completion and next"
abort skipped.inspect unless skipped == 272
puts "#{skipped} Boolean plans contain an unreached non-Boolean break"
