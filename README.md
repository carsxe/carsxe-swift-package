# 🚗 CarsXE API (Swift Package)

[![Swift Version](https://img.shields.io/badge/Swift-5.9+-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/platform-iOS%20%7C%20macOS%20%7C%20tvOS%20%7C%20watchOS-lightgrey.svg)](https://github.com/carsxe/carsxe-swift-package)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**CarsXE** is a powerful and developer-friendly API that gives you instant access to a wide range of vehicle data. From VIN decoding and market value estimation to vehicle history, images, OBD code explanations, and plate recognition, CarsXE provides everything you need to build automotive applications at scale.

🌐 **Website:** [https://carsxe.com](https://carsxe.com)  
📄 **Docs:** [https://docs.carsxe.com](https://docs.carsxe.com)

### Products

- [Vehicle History](https://carsxe.com/vehicle-history)
- [Vehicle Plate Decoder](https://carsxe.com/vehicle-plate-decoder)
- [Vehicle Specifications](https://carsxe.com/vehicle-specifications)
- [International VIN Decoder](https://carsxe.com/international-vin-decoder)
- [Vehicle Images](https://carsxe.com/vehicle-images)
- [Vehicle Recalls](https://carsxe.com/vehicle-recalls)
- [Vehicle Market Value](https://carsxe.com/vehicle-market-value)

To get started with the CarsXE API (Swift package), follow these steps:

1. **Sign up for a CarsXE account:**
   - [Register here](https://api.carsxe.com/register)
   - Add a [payment method](https://api.carsxe.com/dashboard/billing#payment-methods) to activate your subscription and get your API key.

2. **Add the CarsXE Swift Package to Your Project:**

   Add this package to your `Package.swift` dependencies:

   ```swift
   dependencies: [
       .package(url: "https://github.com/carsxe/carsxe-swift-package.git", branch: "main")
   ]
   ```

   When adding the package to your target, include the `carsxe` product in the target dependencies:

   ```swift
   targets: [
       .executableTarget(
           name: "swiftTest",
           dependencies: [
               .product(name: "carsxe", package: "carsxe-swift-package")
           ]
       )
   ]
   ```

   Or add it through Xcode: **File → Add Package Dependencies...** and enter: `https://github.com/carsxe/carsxe-swift-package.git`

3. **Import the CarsXE package into your code:**

   ```swift
   import carsxe
   ```

4. **Initialize the API with your API key:**

   ```swift
   let API_KEY = "YOUR_API_KEY"
   let carsxe = CarsXE(apiKey: API_KEY)
   ```

5. **Use the endpoint methods to access data.**

---

## Usage

The Swift package exposes `async throws` methods that return dynamic JSON as `[String: Any]`. Call them from an async context with `try await`, and use do/catch to handle errors.

Example:

```swift
let API_KEY = "YOUR_API_KEY"
let carsxe = CarsXE(apiKey: API_KEY)
let vin = "WBAFR7C57CC811956"

do {
    let vehicle = try await carsxe.specs(["vin": vin])
    if let input = vehicle["input"] as? [String: Any],
       let vinValue = input["vin"] as? String {
        print("VIN: \(vinValue)")
    } else {
        print("Vehicle response: \(vehicle)")
    }
} catch {
    print("Error: \(error)")
}
```

Example (POST endpoints that accept an image URL):

```swift
do {
    let plateResult = try await carsxe.plateImageRecognition(imageUrl: "https://imagedelivery.net/moyiiSImjJPI_EZVxNMBBw/f49aed53-d736-4370-f3f4-97418841c800/public")
    print(plateResult)
} catch {
    print("Plate image error: \(error)")
}
```

Call these methods from an `async` function, SwiftUI `.task`, or similar async context.

---

## 📚 Endpoints

The CarsXE Swift package provides the following public methods (`async throws`, returning `[String: Any]` unless noted):

### specs — Decode VIN & get full vehicle specifications ([Vehicle Specifications](https://carsxe.com/vehicle-specifications))

Required:

- `vin`  
  Optional:
- `deepdata`
- `disableIntVINDecoding`

Example:

```swift
let vehicle = try await carsxe.specs(["vin": "WBAFR7C57CC811956"])
```

---

### internationalVinDecoder — Decode VIN with worldwide support ([International VIN Decoder](https://carsxe.com/international-vin-decoder))

Required:

- `vin`  
  Example:

```swift
let intvin = try await carsxe.internationalVinDecoder(["vin": "WF0MXXGBWM8R43240"])
```

---

### platedecoder — Decode license plate info (plate, country) ([Vehicle Plate Decoder](https://carsxe.com/vehicle-plate-decoder))

Required:

- `plate`
- `country` (for many countries; may default to "US" when missing)  
  Optional:
- `state` (required for some countries, e.g. US, AU, CA)
- `district` (required for Pakistan)

Example:

```swift
let decodedPlate = try await carsxe.platedecoder(["plate": "7XER187", "state": "CA", "country": "US"])
```

---

### marketValue — Estimate vehicle market value based on VIN ([Vehicle Market Value](https://carsxe.com/vehicle-market-value))

Required:

- `vin`  
  Optional:
- `state`
- `mileage`
- `condition`
  Example:

```swift
let marketvalue = try await carsxe.marketValue([
    "vin": "WBAFR7C57CC811956",
    "state": "CA",
    "mileage": "50000",
    "condition": "average"
])
```

---

### marketValueV1 — Legacy market value (v1)

This is the legacy v1 endpoint (`GET /marketvalue`). It still works for existing integrations. For new code, use `marketValue` (v2), which also supports `state`, `mileage` and `condition`.

> **Note:** This method is not in every release. In a release without it, code that calls it does not compile. To upgrade, use the newest release on [GitHub](https://github.com/carsxe/carsxe-swift-package/tags). If it is still missing, it is not published yet.

Required:

- `vin`

Optional:

- `format` — keep the default, `json`. This SDK parses JSON, so `xml` fails

Example:

```swift
let marketvalueV1 = try await carsxe.marketValueV1(["vin": "WBAFR7C57CC811956"])
```

---

### history — Retrieve vehicle history ([Vehicle History](https://carsxe.com/vehicle-history))

Required:

- `vin`  
  Example:

```swift
let history = try await carsxe.history(["vin": "WBAFR7C57CC811956"])
```

---

### images — Fetch images by make, model, year, trim ([Vehicle Images](https://carsxe.com/vehicle-images))

Required:

- `make`
- `model`  
  Optional:
- `year`, `trim`, `color`, `transparent`, `angle`, `photoType`, `size`, `license`  
  Example:

```swift
let images = try await carsxe.images(["make": "BMW", "model": "X5", "year": "2019"])
```

---

### recalls — Get safety recall data for a VIN ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required:

- `vin`  
  Example:

```swift
let recalls = try await carsxe.recalls(["vin": "1C4JJXR64PW696340"])
```

---

### plateImageRecognition — Read & decode plates from images (POST) ([Vehicle Plate Decoder](https://carsxe.com/vehicle-plate-decoder))

Required:

- `imageUrl` (string)  
  Example:

```swift
let plateImg = try await carsxe.plateImageRecognition(imageUrl: "https://imagedelivery.net/moyiiSImjJPI_EZVxNMBBw/f49aed53-d736-4370-f3f4-97418841c800/public")
```

---

### vinOcr — Extract VINs from images using OCR (POST)

Required:

- `imageUrl` (string)  
  Example:

```swift
let vinocr = try await carsxe.vinOcr(imageUrl: "https://imagedelivery.net/moyiiSImjJPI_EZVxNMBBw/f49aed53-d736-4370-f3f4-97418841c800/public")
```

---

### yearMakeModel — Query vehicle by year, make, model and trim (optional)

Required:

- `year`, `make`, `model`  
  Optional:
- `trim`  
  Example:

```swift
let yymm = try await carsxe.yearMakeModel(["year": "2012", "make": "BMW", "model": "5 Series"])
```

---

### obdcodesdecoder — Decode OBD error/diagnostic codes

Required:

- `code`  
  Example:

```swift
let obdcode = try await carsxe.obdcodesdecoder(["code": "P0115"])
```

---

### lienAndTheft — Get lien and theft information

Required:

- `vin`  
  Example:

```swift
let lienTheft = try await carsxe.lienAndTheft(["vin": "2C3CDXFG1FH762860"])
```

---

### recallsYmm — Get safety recall data by year, make, and model ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required:

- `year`, `make`, `model`  
  Example:

```swift
let recalls = try await carsxe.recallsYmm([
    "year": "2026",
    "make": "toyota",
    "model": "corolla"
])
```

---

### submitBulkRecallBatch — Submit VINs for async bulk recall checking (POST) ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required (at least one):

- `vins` (array of 17-character VIN strings)
- `csv` (inline CSV text)
- `csvUrl` (HTTPS URL to a CSV file)  
  Optional:
- `webhookUrl`  
  Example:

```swift
let submitted = try await carsxe.submitBulkRecallBatch([
    "vins": [
        "1HGBH41JXMN109186",
        "5YJSA1E26HF000001",
        "1C4JJXR64PW696340"
    ],
    "webhookUrl": "https://your-server.com/webhook"
])
```

---

### getBulkRecallBatchStatus — Poll a bulk recalls batch ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required:

- `batchId`  
  Example:

```swift
let status = try await carsxe.getBulkRecallBatchStatus("brb_mnablbn7_wvbaqv")
```

---

### getBulkRecallBatchResults — Retrieve bulk recall results as JSON ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required:

- `batchId`  
  Example:

```swift
let results = try await carsxe.getBulkRecallBatchResults("brb_mnablbn7_wvbaqv")
```

---

### getBulkRecallBatchDownloadUrl / downloadBulkRecallBatch — Download bulk recall results as CSV ([Vehicle Recalls](https://carsxe.com/vehicle-recalls))

Required:

- `batchId`  
  Example:

```swift
let downloadUrl = try carsxe.getBulkRecallBatchDownloadUrl("brb_mnablbn7_wvbaqv")
let csvText = try await carsxe.downloadBulkRecallBatch("brb_mnablbn7_wvbaqv")
```

---

### ymmOptions — Populate year, make, model, and variant dropdowns

Optional:

- `dimension` (`years`, `makes`, `models`, `trims`, `variants`)
- `year`, `make`, `model`, `trim`  
  Example:

```swift
let years = try await carsxe.ymmOptions([:])
let makes = try await carsxe.ymmOptions(["year": "2026"])
let models = try await carsxe.ymmOptions(["make": "Toyota"])
let variants = try await carsxe.ymmOptions([
    "year": "2026",
    "make": "Toyota",
    "model": "Tacoma"
])
```

---

> **Note:** The 14 methods below, from `recallsCampaigns` to `watchlistEvents`, are not in every release. In a release without them, code that calls them does not compile. To upgrade, use the newest release on [GitHub](https://github.com/carsxe/carsxe-swift-package/tags). If they are still missing, they are not published yet.

### recallsCampaigns — Look up a manufacturer [recall campaign](https://carsxe.com/recalls-campaigns) code

`GET /v1/recalls-campaigns`

Required:

- `make`
- `code`

Example:

```swift
let campaign = try await carsxe.recallsCampaigns(["make": "volkswagen", "code": "37M2"])
```

---

### recallsCampaignsBulk — Look up 1 to 100 [recall campaign](https://carsxe.com/recalls-campaigns) codes for one make

`POST /v1/recalls-campaigns/bulk`

Required:

- `make`
- `codes` (array of 1 to 100 codes)

Example:

```swift
let campaigns = try await carsxe.recallsCampaignsBulk(["make": "volkswagen", "codes": ["37M2", "37M3"]])
```

---

### vehicleDimensions — Get measurements, parking category and weight class

`GET /v1/vehicle/dimensions`

Required (exactly one set):

- `vin`
- or `plate` and `state` (US)
- or `year`, `make`, `model` and `trim`

Example:

```swift
let dimensions = try await carsxe.vehicleDimensions(["vin": "3TMKB5FNXRM012539"])
```

---

### vehicleClassify — Get the same dimensions data from a photo of one US plate

`POST /v1/vehicle/classify`

Required:

- `imageUrl` (string, public image URL)

Example:

```swift
let classified = try await carsxe.vehicleClassify(imageUrl: "https://example.com/us-plate.jpg")
```

---

### vehicleTco — Project the [total cost of ownership](https://carsxe.com/vehicle-tco)

`GET /v1/vehicle/tco`

Available on request.

Required:

- `vin`
- `zip`
- `annual_miles` (numeric string)

Optional:

- `years` (numeric string)

Example:

```swift
let tco = try await carsxe.vehicleTco([
    "vin": "4T1BF1FK6HU280187",
    "zip": "20878",
    "annual_miles": "12000"
])
```

---

### collateralScore — Score vehicle collateral risk for lenders

`POST /v1/vehicle/collateral-score`

Available on request.

Required:

- `vin`
- `mileage`
- `zip` (string, to keep leading zeros)

Optional:

- `loan_term_months`

Example:

```swift
let loan: [String: Any] = [
    "vin": "3TMKB5FNXRM012539",
    "mileage": 42000,
    "zip": "20878",
    "loan_term_months": 48
]
let score = try await carsxe.collateralScore(loan)
```

---

### collateralScoreBatchSubmit — Score 1 to 500 vehicles in one batch

`POST /v1/vehicle/collateral-score/batch`

Available on request.

Required:

- `vehicles` (array of dictionaries with the `collateralScore` parameters)

Optional:

- `webhook_url`

Example:

```swift
let scoreBatch = try await carsxe.collateralScoreBatchSubmit(["vehicles": [loan]])
```

---

### collateralScoreBatchStatus — Get batch progress and results

`GET /v1/vehicle/collateral-score/batch`

Available on request.

Required:

- `batchId` (the `batch_id` from `collateralScoreBatchSubmit`)

Example:

```swift
if let batchId = scoreBatch["batch_id"] as? String {
    let scoreResults = try await carsxe.collateralScoreBatchStatus(batchId)
}
```

---

### watchlistRegister — Monitor 1 to 25 VINs and get webhooks for recall and value changes

`POST /v1/watchlist/register`

> **Note:** VIN Watchlist endpoints work only when VIN Watchlist is available (otherwise they return 404), and your account must be on credit billing (otherwise 403).

Store the `webhook_secret` returned for each VIN. You need it to verify webhooks.

Required:

- `vins` (array of 1 to 25 VINs)
- `events` (array of `recall_new`, `recall_remedy_available`, `value_shift`)
- `webhook_url`

Optional:

- `value_alert` (dictionary with `interval_days`, `threshold_percent`, `comparison_days`; only with `value_shift`)
- `metadata` (dictionary)

Example:

```swift
let registered = try await carsxe.watchlistRegister([
    "vins": ["1HGCV1F34LA000001"],
    "events": ["recall_new", "recall_remedy_available", "value_shift"],
    "webhook_url": "https://example.com/webhooks/carsxe-watchlist",
    "value_alert": ["interval_days": 7, "threshold_percent": 8, "comparison_days": 30]
])
```

---

### watchlistUnregister — Stop monitoring 1 to 25 VINs

`DELETE /v1/watchlist/unregister`

Required:

- `vins` (array of 1 to 25 VINs)

Example:

```swift
let unregistered = try await carsxe.watchlistUnregister(["vins": ["1HGCV1F34LA000001"]])
```

---

### watchlist — List monitored VINs

`GET /v1/watchlist`

Optional:

- `limit` (numeric string)
- `cursor` (the `next_cursor` of the previous page)

Example:

```swift
let watched = try await carsxe.watchlist(["limit": "25"])
```

---

### watchlistDashboard — Get a summary of the monitored fleet

`GET /v1/watchlist/dashboard`

No parameters.

Example:

```swift
let fleet = try await carsxe.watchlistDashboard()
```

---

### watchlistTest — Send a test webhook event for a registered VIN

`POST /v1/watchlist/test`

Required:

- `vin`

Example:

```swift
let testEvent = try await carsxe.watchlistTest(["vin": "1HGCV1F34LA000001"])
```

---

### watchlistEvents — List webhook events and delivery status

`GET /v1/watchlist/events`

Optional:

- `limit` (numeric string)
- `cursor` (the `next_cursor` of the previous page)

Example:

```swift
let events = try await carsxe.watchlistEvents(["limit": "25"])
```

---

## Notes & Best Practices

- Parameter requirements: Each endpoint requires specific parameters—see the Required/Optional fields above.
- Return values: JSON endpoints return Swift dictionaries (`[String: Any]`). `getBulkRecallBatchDownloadUrl` is a sync URL builder (`throws` → `String`). `downloadBulkRecallBatch` is `async throws` and returns CSV text.
- Error handling: Use do/catch with `try await` to handle errors from the API wrapper.
- API key: It is sent in the request URL. Error messages never contain the request URL or the key. `getBulkRecallBatchDownloadUrl` returns a URL that contains your key, so do not log or share it.
- Concurrency: HTTP methods use Swift concurrency (`URLSession.data(for:)` on Apple platforms). Call them from an async context — they no longer block a thread with a semaphore.
- Serialization: If you need to pass results between threads/tasks, consider serializing to Data (JSON) or decoding into Codable types before dispatching.
- More info: For advanced usage and full details, visit the [official API documentation](https://docs.carsxe.com).

---

## Overall

CarsXE API provides a wide range of powerful, easy-to-use tools for accessing and integrating vehicle data into your applications and services. Whether you're a developer or a business owner, you can quickly get the information you need to take your projects to the next level—without hassle or inconvenience.
