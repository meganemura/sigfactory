# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

# Only the verification tools write these directories. The gem reads
# contracts alone and never needs the review archive.
module ContractFiles
  def self.contracts(text)
    doc = JSON.parse(text)
    rows = doc.fetch("contracts").group_by { _1.fetch("name").partition(": ").first }
    rows.to_h do |name, entries|
      raise ArgumentError, "invalid contract path: #{name}" unless name.match?(%r{\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*/[a-z][a-z0-9_]*\z})

      ["#{name}.json", JSON.pretty_generate(doc.merge("contracts" => entries)) + "\n"]
    end
  end

  # Two contracts may review different methods of the same source file.
  # Keep the review key in the JSON. Its digest gives a bounded file name
  # independent of punctuation, changes to the claim and insertion order.
  def self.review_path(key)
    gem, source, method = key.split(" ", 3)
    raise ArgumentError, "invalid review key: #{key}" unless method && gem.match?(/\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/)

    stem = File.basename(source, ".rb").gsub(/[^a-zA-Z0-9_-]/, "_")[0, 48]
    "#{gem}/#{stem}-#{Digest::SHA256.hexdigest(key)}.json"
  end

  def self.reviews(doc)
    form = doc.fetch("form")
    doc.except("form").to_h do |key, entry|
      [review_path(key), JSON.generate("form" => form, key => entry) + "\n"]
    end
  end

  def self.read_reviews(path)
    dir = path.delete_suffix(".json")
    if File.directory?(dir) && File.exist?("#{dir}.json")
      raise ArgumentError, "both #{dir}/ and #{dir}.json exist; reconcile the review files"
    end
    return JSON.parse(File.read(path)) if File.file?(path)

    files = Dir.glob("**/*.json", base: path)
    raise ArgumentError, "#{path}: empty review directory" if files.empty?

    result = {}
    files.each do |file|
      row = JSON.parse(File.read(File.join(path, file)))
      form = row.fetch("form")
      row.delete("form")
      key, entry = row.first
      raise ArgumentError, "#{file}: misplaced review" unless row.size == 1 && file == review_path(key)

      result["form"] ||= form
      raise ArgumentError, "#{file}: inconsistent digest form" unless form == result["form"]

      result[key] = entry
    end
    # The old review list visited method keys in lexical order. Digest
    # filenames deliberately have no bearing on review or report order.
    { "form" => result.delete("form") }.merge(result.sort.to_h)
  end

  def self.matches?(dir, expected)
    Dir.glob("**/*.json", base: dir).sort == expected.keys.sort &&
      expected.all? { |file, body| File.binread(File.join(dir, file)) == body.b }
  end

  def self.write(dir, expected)
    expected.each do |file, body|
      target = File.join(dir, file)
      next if File.file?(target) && File.binread(target) == body.b

      FileUtils.mkdir_p(File.dirname(target))
      File.binwrite(target, body)
    end
    (Dir.glob("**/*.json", base: dir) - expected.keys).each { File.unlink(File.join(dir, _1)) }
  end
end
