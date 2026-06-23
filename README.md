# Mapbox Draggable Pins Example

A SwiftUI + Mapbox example demonstrating how to efficiently render thousands of map pins while supporting drag & drop for selected pins.

## ✨ Features

- Render thousands of pins using `PointAnnotationGroup`
- Drag & drop selected pins
- Add pins by tapping on the map
- Remove selected pins
- Automatic viewport fitting
- Optimized for large datasets

## 🚀 Project Setup

### 1. Create a Mapbox Access Token

https://account.mapbox.com/access-tokens/

### 2. Create `Secrets.xcconfig`

```xcconfig
MAPBOX_ACCESS_TOKEN = pk.your_mapbox_token_here
```

### 3. Configure Info.plist

```xml
<key>MBXAccessToken</key>
<string>$(MAPBOX_ACCESS_TOKEN)</string>
```