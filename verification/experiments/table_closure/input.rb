# frozen_string_literal: true

require "prism"

module Input
  def self.read(root)
    files = Dir.glob("#{root}/app/**/*.rb").reject { _1.include?("/vendor/") }.sort
    raise "No Ruby sources" if files.empty?

    parts = files.map do |path|
      source = File.read(path, encoding: "UTF-8")
      parsed = Prism.parse(source)
      raise "Cannot combine an invalid file or a file containing __END__" unless parsed.success? && !parsed.data_loc

      source
    end
    joined = parts.join("\n")
    parsed = Prism.parse(joined)
    raise "Cannot parse combined sources" unless parsed.success? && !parsed.data_loc

    joined
  end
end
