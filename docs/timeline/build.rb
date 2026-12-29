# frozen_string_literal: true

require "cgi"
require "date"
require "erb"
require "fileutils"

module Timeline
  Post = Data.define(:day, :clock, :source, :label, :tag, :title, :body)

  def self.posts(lines)
    seen = {}
    lines.reverse.map do |line|
      stamp, source, tag, title, body = line.chomp.split("\t", -1)
      raise "Invalid post: #{line}" if [tag, title, body].any? { |field| field.to_s.strip.empty? }
      day, clock = stamp.split("T")
      Date.iso8601(day)
      if source == "journal" && stamp == day
        path = "docs/research/#{day[0, 7]}/#{day[-2, 2]}.md"
        raise "Missing #{path}" unless File.file?(File.join(__dir__, "../..", path))
        source = "blob/main/#{path}"
        label = "研究日誌"
      else
        raise "Invalid time" unless clock&.match?(/\A(?:[01]\d|2[0-3]):[0-5]\d\z/) && stamp == "#{day}T#{clock}"
        label = case source
                when %r{\Apull/([1-9]\d*)\z} then "PR ##{$1}"
                when %r{\Acommit/([a-f0-9]{40})\z} then $1[0, 8]
                else raise "Invalid source: #{source}"
                end
      end
      raise "Duplicate #{source}" if seen[source]
      seen[source] = true
      Post.new(day, clock, source, label, tag, title, body)
    end.sort_by.with_index { |post, i| [post.day, post.clock.to_s, -i] }.reverse
  end

  def self.build(folder)
    days = posts(File.readlines(File.join(__dir__, "posts.tsv"))).group_by(&:day)
    page = ERB.new(File.read(File.join(__dir__, "index.html.erb"))).result_with_hash(days: days)
    FileUtils.mkdir_p(folder)
    %w[manager.png avatar.png style.css].each { |file| FileUtils.cp(File.join(__dir__, file), folder) }
    File.write(File.join(folder, "index.html"), page)
  end
end
