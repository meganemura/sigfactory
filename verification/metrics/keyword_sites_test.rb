# frozen_string_literal: true

require_relative "keyword_sites"
require_relative "../lean/selector_replay"

def extract(body)
  parsed = Prism.parse("def sample(h); #{body}; end")
  raise unless parsed.success?

  KeywordSites.extract(parsed.value.statements.body.first)
end

["h[:k] ||= nil", "h[:k] if true", "h[x]", "h&.[](:k)", "h[:k] = f", "h.delete(:k) {}",
 "h[:x]", "h = {}", "other(h)", "h[:k]; return"].each do |expr|
  raise expr if extract("h[:k]; #{expr}")
end

terms = { observe: ".observe", delete: ".effect (.write 0 0 false)", insert: ".effect (.write 0 0 true)" }
lines = ["import KeywordSites", "open Sigfactory.KeywordSites"]
count = recovered = 0
1.upto(4) do |length|
  ["h[:k]", "h.delete(:k)", "h[:k] = nil"].repeated_permutation(length) do |trace|
    next unless trace.include?("h[:k]")

    body = trace.join("; ")
    key, steps = extract(body)
    raise body unless key == "k"

    [true, false].each do |initial|
      # Missing fetch raises even when its value is discarded.
      h = initial ? { k: nil } : {}
      ok = begin
        trace.each do |expr|
          case expr
          when "h[:k]" then h.fetch(:k)
          when "h.delete(:k)" then h.delete(:k)
          when "h[:k] = nil" then h[:k] = nil
          else raise expr
          end
        end
        true
      rescue KeyError
        false
      end
      recovered += 1 if initial && ok && steps.include?(:delete)
      lines << "#guard check 0 0 #{initial} [#{steps.map { |s| terms.fetch(s) }.join(', ')}] == #{ok}"
      count += 1
    end
  end
end
SelectorReplay.verify(lines)
puts "#{count} traces, #{recovered} accepted despite deletion, 10 rejected forms"
