package com.midnightglasser.wavely

import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.google.accompanist.material3.navigationbar1.bottomnavigation
import com.google.accompanist.material3.navigationbar1.bottomnavitem

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            WavelyTheme {
                Surface(color = MaterialTheme.colorScheme.background) {
                    App()
                }
            }
        }
    }
}

@Composable
fun App() {
    val context = LocalContext.current
    var selectedIndex by remember { mutableStateOf(0) }
    val tabs = listOf(
        "Home",
        "New", 
        "Radio",
        "Library",
        "Search"
    )
    
    Scaffold(
        bottomBar = {
            BottomNavigation(
                selectedIndex = selectedIndex,
                onSelectedIndexChange = { selectedIndex = it },
                content = { index ->
                    BottomNavItem(
                        selected = selectedIndex == index,
                        label = tabs[index],
                        onClick = { selectedIndex = index }
                    )
                }
            )
        }
    ) {
        Column(horizontalAlignment = androidx.compose.ui.Alignment.Horizontal.Center) {
            tabs[index].let { text ->
                Surface(
                    modifier = Modifier.fillMaxSize().padding(16.dp),
                    color = androidx.compose.ui.color(androidx.compose.ui.graphics.Color.Transparent)
                ) {
                    when (index) {
                        0 -> HomeScreen()
                        1 -> NewScreen()
                        2 -> RadioScreen()
                        3 -> LibraryScreen()
                        4 -> SearchScreen()
                        else -> Text("Tab $index")
                    }
                }
            }
        }
    }
}
