# frozen_string_literal: true

require_relative "memo_compare"
require_relative "memo_attributes"

module MemoEvidence
  extend self

  # A partial proof of the return, never a verified-methods report.
  def compare(off, on, external: {})
    MemoCompare.compare(off, on)
    _, _, before, = MemoCompare.read(off)
    files, _, after, = MemoCompare.read(on)
    texts = files.transform_keys { _1.delete_prefix("lib/") }
    rows = MemoAttributes.scan(texts, external)
    return {} if rows.empty?
    assignments = JSON.parse(File.readlines(File.join(on, "memo.jsonl")).last, symbolize_names: true)
                      .map { Sigfactory::Results::Assignment.new(**_1) }
    declarations = Dir.glob("sig/sigfactory/**/*.rbs", base: on).filter_map do |f|
      text = File.read(File.join(on, f))
      decls = RBS::Parser.parse_signature(text).last
      [decls.first.name.to_s, text] if decls.one? && decls.first.is_a?(RBS::AST::Declarations::Class)
    end.group_by(&:first)
    rows.map do |file, line, field, _, reasons|
      next :writes unless reasons.empty?
      path = "lib/#{file}"
      matches = assignments.select { _1.path == path && _1.line == line && _1.name == field }
      next :assignment unless matches.one?
      a = matches.first
      next :unknown unless a.owner && a.within
      key = "#{a.owner.delete_prefix('::')}##{a.within}"
      next :not_gained unless (after - before).include?(key)
      signatures = declarations.fetch(a.owner, [])
      next :declaration unless signatures.one?
      begin
        MemoConstructor.check(files.fetch(path), path, signatures.first.last, a.within.to_sym, assignments)
        :conditional
      rescue ArgumentError
        :unsupported
      end
    end.tally
  end
end

if $PROGRAM_NAME == __FILE__
  require "active_record"
  raise unless ActiveRecord::Base.superclass.equal?(Object)
  puts JSON.pretty_generate(MemoEvidence.compare(*ARGV, external: { "ActiveRecord::Base" => nil }))
end
