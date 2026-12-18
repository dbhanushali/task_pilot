# awesome_print is a development-only gem; guard so production boot never
# references it when Bundler excludes the development group.
if defined?(AwesomePrint)
  AwesomePrint.defaults = {
    indent: 2,
    ruby19_syntax: true,
    object_id: false
  }
end
