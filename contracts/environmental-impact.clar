;; Environmental Impact Contract
;; Tracks environmental metrics and sustainability reporting

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-FARMER-NOT-FOUND (err u401))
(define-constant ERR-REPORT-NOT-FOUND (err u402))
(define-constant ERR-INVALID-INPUT (err u403))
(define-constant ERR-INVALID-METRIC (err u404))

;; Data Variables
(define-data-var next-report-id uint u1)

;; Data Maps
(define-map environmental-reports
  { report-id: uint }
  {
    farmer-id: uint,
    reporting-period: (string-ascii 20),
    carbon-footprint: uint,
    water-usage: uint,
    energy-consumption: uint,
    waste-generated: uint,
    biodiversity-score: uint,
    soil-health-score: uint,
    report-date: uint,
    verified: bool,
    verifier: (optional principal)
  }
)

(define-map farmer-reports
  { farmer-id: uint }
  { report-ids: (list 100 uint) }
)

(define-map sustainability-metrics
  { farmer-id: uint, metric-type: (string-ascii 50) }
  {
    current-value: uint,
    target-value: uint,
    improvement-percentage: int,
    last-updated: uint
  }
)

(define-map carbon-credits
  { farmer-id: uint }
  {
    total-credits: uint,
    available-credits: uint,
    sold-credits: uint,
    credit-price: uint,
    last-calculation: uint
  }
)

;; Public Functions

;; Submit environmental report
(define-public (submit-environmental-report
  (farmer-id uint)
  (reporting-period (string-ascii 20))
  (carbon-footprint uint)
  (water-usage uint)
  (energy-consumption uint)
  (waste-generated uint)
  (biodiversity-score uint)
  (soil-health-score uint))
  (let
    (
      (report-id (var-get next-report-id))
    )
    (asserts! (> (len reporting-period) u0) ERR-INVALID-INPUT)
    (asserts! (<= biodiversity-score u100) ERR-INVALID-INPUT)
    (asserts! (<= soil-health-score u100) ERR-INVALID-INPUT)

    (map-set environmental-reports
      { report-id: report-id }
      {
        farmer-id: farmer-id,
        reporting-period: reporting-period,
        carbon-footprint: carbon-footprint,
        water-usage: water-usage,
        energy-consumption: energy-consumption,
        waste-generated: waste-generated,
        biodiversity-score: biodiversity-score,
        soil-health-score: soil-health-score,
        report-date: block-height,
        verified: false,
        verifier: none
      }
    )

    ;; Add to farmer's reports
    (let
      (
        (current-reports (default-to { report-ids: (list) } (map-get? farmer-reports { farmer-id: farmer-id })))
        (updated-reports (unwrap! (as-max-len? (append (get report-ids current-reports) report-id) u100) ERR-INVALID-INPUT))
      )
      (map-set farmer-reports
        { farmer-id: farmer-id }
        { report-ids: updated-reports }
      )
    )

    (var-set next-report-id (+ report-id u1))
    (ok report-id)
  )
)

;; Verify environmental report (admin only)
(define-public (verify-report (report-id uint))
  (let
    (
      (report (unwrap! (map-get? environmental-reports { report-id: report-id }) ERR-REPORT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set environmental-reports
      { report-id: report-id }
      (merge report {
        verified: true,
        verifier: (some tx-sender)
      })
    )
    (ok true)
  )
)

;; Update sustainability metric
(define-public (update-sustainability-metric
  (farmer-id uint)
  (metric-type (string-ascii 50))
  (current-value uint)
  (target-value uint))
  (let
    (
      (previous-metric (map-get? sustainability-metrics { farmer-id: farmer-id, metric-type: metric-type }))
      (improvement (if (is-some previous-metric)
                     (let
                       (
                         (prev-value (get current-value (unwrap! previous-metric ERR-INVALID-METRIC)))
                       )
                       (if (> current-value u0)
                         (/ (* (- (to-int current-value) (to-int prev-value)) 100) (to-int prev-value))
                         0))
                     0))
    )
    (asserts! (> (len metric-type) u0) ERR-INVALID-INPUT)
    (asserts! (> target-value u0) ERR-INVALID-INPUT)

    (map-set sustainability-metrics
      { farmer-id: farmer-id, metric-type: metric-type }
      {
        current-value: current-value,
        target-value: target-value,
        improvement-percentage: improvement,
        last-updated: block-height
      }
    )
    (ok true)
  )
)

;; Calculate carbon credits
(define-public (calculate-carbon-credits (farmer-id uint) (carbon-reduction uint) (credit-price uint))
  (let
    (
      (current-credits (default-to { total-credits: u0, available-credits: u0, sold-credits: u0, credit-price: u0, last-calculation: u0 }
                                  (map-get? carbon-credits { farmer-id: farmer-id })))
      (new-credits (/ carbon-reduction u1000)) ;; 1 credit per 1000 units of carbon reduction
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> carbon-reduction u0) ERR-INVALID-INPUT)
    (asserts! (> credit-price u0) ERR-INVALID-INPUT)

    (map-set carbon-credits
      { farmer-id: farmer-id }
      {
        total-credits: (+ (get total-credits current-credits) new-credits),
        available-credits: (+ (get available-credits current-credits) new-credits),
        sold-credits: (get sold-credits current-credits),
        credit-price: credit-price,
        last-calculation: block-height
      }
    )
    (ok new-credits)
  )
)

;; Sell carbon credits
(define-public (sell-carbon-credits (farmer-id uint) (credits-to-sell uint) (buyer principal))
  (let
    (
      (current-credits (unwrap! (map-get? carbon-credits { farmer-id: farmer-id }) ERR-FARMER-NOT-FOUND))
    )
    (asserts! (>= (get available-credits current-credits) credits-to-sell) ERR-INVALID-INPUT)
    (asserts! (> credits-to-sell u0) ERR-INVALID-INPUT)

    (map-set carbon-credits
      { farmer-id: farmer-id }
      (merge current-credits {
        available-credits: (- (get available-credits current-credits) credits-to-sell),
        sold-credits: (+ (get sold-credits current-credits) credits-to-sell)
      })
    )

    (let
      (
        (total-price (* credits-to-sell (get credit-price current-credits)))
      )
      (ok { credits-sold: credits-to-sell, total-price: total-price })
    )
  )
)

;; Read-only Functions

;; Get environmental report
(define-read-only (get-environmental-report (report-id uint))
  (map-get? environmental-reports { report-id: report-id })
)

;; Get farmer reports
(define-read-only (get-farmer-reports (farmer-id uint))
  (map-get? farmer-reports { farmer-id: farmer-id })
)

;; Get sustainability metric
(define-read-only (get-sustainability-metric (farmer-id uint) (metric-type (string-ascii 50)))
  (map-get? sustainability-metrics { farmer-id: farmer-id, metric-type: metric-type })
)

;; Get carbon credits
(define-read-only (get-carbon-credits (farmer-id uint))
  (map-get? carbon-credits { farmer-id: farmer-id })
)

;; Calculate environmental score
(define-read-only (calculate-environmental-score (farmer-id uint))
  (let
    (
      (reports (map-get? farmer-reports { farmer-id: farmer-id }))
    )
    (match reports
      farmer-reports-data
        (if (> (len (get report-ids farmer-reports-data)) u0)
          (let
            (
              (latest-report-id (unwrap! (element-at (get report-ids farmer-reports-data)
                                                   (- (len (get report-ids farmer-reports-data)) u1))
                                        (err u0)))
              (latest-report (map-get? environmental-reports { report-id: latest-report-id }))
            )
            (match latest-report
              report (ok (/ (+ (get biodiversity-score report) (get soil-health-score report)) u2))
              (err u0)
            )
          )
          (err u0))
      (err u0)
    )
  )
)

;; Check if farmer has verified reports
(define-read-only (has-verified-reports (farmer-id uint))
  (match (map-get? farmer-reports { farmer-id: farmer-id })
    farmer-reports-data (fold check-verified-report (get report-ids farmer-reports-data) false)
    false
  )
)

;; Helper function to check verified reports
(define-private (check-verified-report (report-id uint) (acc bool))
  (if acc
    acc
    (match (map-get? environmental-reports { report-id: report-id })
      report (get verified report)
      false
    )
  )
)

;; Get next report ID
(define-read-only (get-next-report-id)
  (var-get next-report-id)
)
