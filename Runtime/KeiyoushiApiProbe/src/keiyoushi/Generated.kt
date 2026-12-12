package keiyoushi.source

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import fixture.ProbeSource

/** Mirrors the current generated entry-point binary contract. */
class Generated : SourceFactory {
    override fun createSources(): List<Source> = listOf(ProbeSource())
}
