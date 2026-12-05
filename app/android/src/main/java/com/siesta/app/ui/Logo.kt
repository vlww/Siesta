package com.siesta.app.ui

import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.svg.SvgDecoder

/** The ONE logo component: brand/siesta_wordmark_white.svg as-is (copied into assets at build time). */
@Composable
fun Logo(height: Dp = 28.dp, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current
    AsyncImage(
        model = ImageRequest.Builder(ctx).data("file:///android_asset/siesta_wordmark_white.svg")
            .decoderFactory(SvgDecoder.Factory()).build(),
        contentDescription = "siesta",
        modifier = modifier.height(height),
    )
}
