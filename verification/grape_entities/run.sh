#!/bin/sh
# Prints one line a case: what the request did, and what the checker said.
#   GEM_HOME=(grape and grape-entity) sh run.sh CHECKOUT DIR
# CHECKOUT is a checkout of this repository whose bundle holds the checkers.
here=$(cd "$(dirname "$0")" && pwd)
ruby -W0 "$here/write.rb" "$2" || exit 1
cd "$2" || exit 1
unset GEM_HOME GEM_PATH
for checker in ${CHECKERS:-steep scarp}; do
  BUNDLE_GEMFILE="$1/Gemfile" bundle exec "$checker" check > "$checker.txt" 2>&1
done
ruby -e '
  said = %w[steep scarp].to_h { |c| [c, File.exist?("#{c}.txt") ? File.read("#{c}.txt").scan(%r{lib/(C\d+)\.rb.*?Diagnostic ID: (\S+)}m).group_by(&:first).transform_values { |r| r.map { _1[1].delete_prefix("Ruby::") }.uniq.join(",") } : {}] }
  File.readlines("results.txt", chomp: true).each do |line|
    mod, name, answer, kept = line.split("\t")
    refused = kept == "true" && said.values.any? { _1.key?(mod) }
    verdict = answer.start_with?("works") ? (refused ? "FALSE" : "ok") : (refused ? "found" : "unseen")
    puts format("%-7s %-62s %-50s %s", verdict, name[0, 62], answer[0, 50], said.map { |c, h| "#{c}:#{h[mod] || "-"}" }.join(" "))
  end'
