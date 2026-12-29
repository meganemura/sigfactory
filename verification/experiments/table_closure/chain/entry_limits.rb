# frozen_string_literal: true

require_relative "absent_limits"
require_relative "paid_formal"

module Chain
  class EntryLimits
    # Lexical screen only. Includes comments and markup deliberately.
    def self.words(root, pattern)
      Dir.glob(File.join(root, pattern)).each_with_object(Set.new) do |path, names|
        next unless File.file?(path) && !File.symlink?(path) && !path.include?("/vendor/")
        names.merge(File.binread(path).scan(/[A-Za-z_]\w*[?!]?/))
      end
    end

    def self.screen(ids, views, other)
      ids.to_h do |id|
        name = id.split("#", 2).last.delete_prefix("self.").split("(", 2).first
        kind = if views.include?(name)
                 :view_token
               elsif other.include?(name)
                 :support_token
               else
                 :no_token
               end
        [id, kind]
      end
    end

    def self.split(data, roots)
      data.zip(roots).map do |row,root|
        ids = row.last.select { |_,v| v == :no_reference }.keys
        views = words(root, "app/views/**/*.{erb,haml,slim,builder,jbuilder}")
        other = words(root, "{config,lib}/**/*.rb")
        [*row.take(5), screen(ids, views, other)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PaidFormal.gather(*_1) })
  incoming = Chain::IncomingLimits.split(data, pairs.map { Chain::IncomingLimits.reasons(*_1) })
  absent = Chain::AbsentLimits.split(incoming, pairs.map(&:first))
  split = Chain::EntryLimits.split(absent, pairs.map(&:first))
  p split.flat_map { _1.last.values }.tally
  Chain::PaidLimits.report(split, Chain::PaidLimits.trials(split), pairs.map(&:last))
end
