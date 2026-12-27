# frozen_string_literal: true

# Reproduce the human report on stdout for one saved JSON stream.
# A stream does not contain checked claims or inference round counts.
require "json"
require_relative "../../lib/sigfactory/leaks"

module Render
  def self.show(input, output, diagnostics = $stderr)
    rows = input.each_line.map do |line|
      row = JSON.parse(line)
      Sigfactory::Leaks::Leak.new(*Sigfactory::Leaks::Leak.members.map { row.fetch(_1.to_s) })
    end
    diagnostics.puts "#{rows.size} input rows"
    Sigfactory::Leaks.groups(rows, by_file: true).each do |lines|
      output.puts Sigfactory::Leaks.describe(rows, lines)
    end
  end
end

Render.show(ARGF, $stdout) if $PROGRAM_NAME == __FILE__
