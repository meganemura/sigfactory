# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../facts"

module Sigfactory
  # The models of which some text reads a value from before a change, as
  # `order.status_was`. A record that a query loads with chosen columns
  # raises for a column that is left out, but these readers give a bare
  # Object there, and the ones of a belongs_to give nil for a yes or no, so
  # the signatures type no such query of the model.
  #
  # The name alone counts, wherever a text spells it: a receiver that the
  # text does not show may be such a record. A name that a text computes
  # needs no place here, since the checker gives such a call no type.
  #
  # A relation of chosen columns also hands out its own list of them, as
  # `relation.select_values`, and code that changes that list changes what
  # the records hold with no writer of the relation (chosen_list). No text
  # shows whose relation it is, so such a place counts for every model.
  #
  # Pure: the texts and the models in, each model with the first place out.
  # Knows nothing of Prism, files, Rails, or Steep.
  module EarlierValues
    READS = /(?<![A-Za-z0-9_])(?:saved_change_to_(\w+)|([a-z_]\w*?)_(?:was|change|in_database|previously_was|previous_change|before_last_save|change_to_be_saved))(?![\w?!])/ #: Regexp
    LINKS = /(?<![A-Za-z0-9_])([a-z_]\w*?)_(?:previously_)?changed\?/ #: Regexp

    # What reads the list by the relation's reader, also by a name with a
    # computed start, or out of the Hash that holds it (`relation.values`).
    LIST = /(?<![A-Za-z0-9_])select_values(?!\w)|\}_values(?!\w)|\[\s*:select\s*[\],]|\b(?:fetch|dig|values_at|fetch_values|slice|delete)[ (]\s*:select(?!\w)|[:"']@values(?!\w)/ #: Regexp

    # @rbs texts: Hash[String, String]
    # @rbs models: Array[Facts::Model]
    #: (Hash[String, String], Array[Facts::Model]) -> Hash[String, String]
    def self.found(texts, models)
      return {} if models.empty?

      reads = places(texts, READS)
      links = places(texts, LINKS)
      models.filter_map do |model|
        names = model.attributes.map(&:name) + model.virtual_attributes.map(&:name) + model.aliases.keys
        place = names.lazy.filter_map { reads[_1] }.first || model.associations.lazy.filter_map { links[_1.name] }.first
        [model.name, place] if place
      end.to_h
    end

    # The first place where a text may read the list of a relation's columns.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.chosen_list(texts) = places(texts, LIST).values.first

    # The first place of each name that the pattern takes out of the texts.
    # @rbs texts: Hash[String, String]
    # @rbs pattern: Regexp
    #: (Hash[String, String], Regexp) -> Hash[String, String]
    def self.places(texts, pattern)
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        text.scrub.each_line.with_index(1) do |line, number|
          line.scan(pattern) { |names| found[Array(names).join] ||= "#{path}:#{number}" }
        end
      end
      found
    end
    private_class_method :places
  end
end
