' Test-only helpers for the tests that need catalog 2 (CatalogV2Recipes.kt) as recipes: tests/catalog.test.brs and
' tests/recipeResolver.test.brs. The test that includes this file defines `srcGenre` and `srcYears` (sources of RulesSources.bs's shape) and
' counts failures in `m.failed`.

' --- catalog 2 (CatalogV2Recipes.kt): plain recipes, built from the reference's data --------------------------------------------

' Catalog 2's recipe(): its Kids band (1 to 99, `kidsAtTwo` for the numbers now Family or Teen) gets no exclusions, every other band the kids' genres; the ordering and hints are the spec's.
function v2RecipesOf(specs as object) as object
    kidsGenres = []
    for each name in KidHoldGenres()
        kidsGenres.push(srcGenre(name))
    end for
    out = []
    for each spec in specs
        sources = []
        for each entry in spec.sources
            if RulesStrEq(entry[0], "yearRange")
                sources.push(srcYears(entry[1], entry[2]))
            else
                sources.push({ kind: entry[0], name: entry[1], extras: [] })
            end if
        end for
        exclusions = kidsGenres
        if RulesStrEq(spec.band, "kids") or spec.lookup("kidsAtTwo") = true
            exclusions = []
        end if
        hints = spec.lookup("hints")
        if type(hints) <> "roArray"
            hints = []
        end if
        optIn = false
        if (type(spec.lookup("optIn")) = "Boolean" or type(spec.lookup("optIn")) = "roBoolean")
            optIn = spec.optIn
        end if
        made = RecipeNew({
            key: spec.key,
            name: spec.name,
            personality: spec.says,
            band: spec.band,
            number: spec.number,
            optIn: optIn,
            sources: sources,
            exclusions: exclusions,
            maxRating: spec.lookup("rating"),
            ordering: spec.lookup("ordering"),
            collectionHints: hints
        })
        if not made.ok
            print "FAIL catalog 2 recipe " + spec.key + ": " + made.reason
            m.failed = m.failed + 1
            return out
        end if
        out.push(made.value)
    end for
    return out
end function

