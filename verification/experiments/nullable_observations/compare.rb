# frozen_string_literal: true

require "open3"

model = File.read(File.join(__dir__, "Observer.lean")) + <<~LEAN
  open Shop.Observation
  def inputs : Nat → List (List Value)
    | 0 => [[]]
    | n + 1 =>
      let values : List Value := [none, some false, some true]
      values.flatMap fun v => (inputs n).map (v :: ·)

  #eval show IO Unit from do
    for stop in [some true, some true, some false, none, none] do
      for n in [0:5] do
        for xs in inputs n do
          let bits := (visits truth stop xs).map fun b => if b then "1" else "0"
          IO.println ("trace=" ++ String.join bits)
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: model, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
expected = log.lines.map(&:strip)
count = 0
%i[any? find all? select reject].each do |method|
  (0..4).each do |size|
    [nil, false, true].repeated_permutation(size) do |xs|
      results = [xs, xs.map { |v| v || false }].map do |values|
        trace = +""
        values.each_index.to_a.public_send(method) do |i|
          raise "visit order" unless i == trace.size

          trace << (values[i] ? "1" : "0")
          values[i]
        end.tap do
          raise [method, values, trace].inspect unless "trace=#{trace}" == expected.fetch(count)
        end
      end
      raise [method, xs, results].inspect unless results.first == results.last

      count += 1
    end
  end
end
raise "plan count" unless count == 605 && expected.size == count

changed = [nil, [], [:shop], [:other]].select do |targets|
  raw = targets&.any? { |target| target == :shop }
  collapsed = raw || false
  raise "positive test" unless (raw == true) == (collapsed == true)

  (raw != false) != (collapsed != false)
end
raise "missing counterexample" unless changed == [nil]

puts "#{count} plans matched twice. Only missing targets changed under != false."
