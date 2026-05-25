BEGIN;

CREATE TABLE operators (
    operator_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    operator_name VARCHAR(100) NOT NULL,
    country_code CHAR(2) NOT NULL CHECK (LENGTH(country_code) = 2),
    mcc_mnc VARCHAR(6) NOT NULL UNIQUE,
    contact_email VARCHAR(150),
    status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'terminated'))
);
COMMENT ON TABLE operators IS 'Справочник телеком-операторов (MNC/MCC, страна, статус)';

CREATE TABLE subscribers (
    subscriber_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    imsi VARCHAR(20) NOT NULL UNIQUE,
    msisdn VARCHAR(20) NOT NULL UNIQUE,
    home_operator_id BIGINT NOT NULL REFERENCES operators(operator_id) ON DELETE RESTRICT,
    roaming_eligible BOOLEAN NOT NULL DEFAULT TRUE,
    tariff_plan VARCHAR(50) NOT NULL
);
COMMENT ON TABLE subscribers IS 'Абоненты с привязкой к домашнему оператору и разрешением на роуминг';

CREATE TABLE roaming_agreements (
    agreement_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    home_operator_id BIGINT NOT NULL REFERENCES operators(operator_id) ON DELETE RESTRICT,
    roaming_operator_id BIGINT NOT NULL REFERENCES operators(operator_id) ON DELETE RESTRICT,
    agreement_date DATE NOT NULL,
    expiry_date DATE,
    settlement_currency CHAR(3) NOT NULL DEFAULT 'USD',
    status VARCHAR(20) NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'active', 'terminated')),
    
    CONSTRAINT chk_different_operators CHECK (home_operator_id <> roaming_operator_id),
    CONSTRAINT chk_agreement_dates CHECK (expiry_date IS NULL OR expiry_date >= agreement_date)
);
COMMENT ON TABLE roaming_agreements IS 'Двусторонние договоры о межоператорском обмене и роуминге';

CREATE TABLE tariff_rates (
    rate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    agreement_id BIGINT NOT NULL REFERENCES roaming_agreements(agreement_id) ON DELETE CASCADE,
    service_type VARCHAR(20) NOT NULL CHECK (service_type IN ('voice', 'sms', 'data_3g', 'data_4g', 'data_5g')),
    currency CHAR(3) NOT NULL,
    rate_per_unit   DECIMAL(8,4) NOT NULL CHECK (rate_per_unit >= 0),
    unit_type VARCHAR(10) NOT NULL CHECK (unit_type IN ('minute', 'mb', 'sms')),
    valid_from DATE NOT NULL,
    valid_to DATE,
    
    CONSTRAINT chk_rate_dates CHECK (valid_to IS NULL OR valid_to >= valid_from)
);
COMMENT ON TABLE tariff_rates IS 'Ставки взаиморасчётов по соглашениям, действуют в определённые периоды';

CREATE TABLE roaming_sessions (
    session_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscriber_id BIGINT NOT NULL REFERENCES subscribers(subscriber_id) ON DELETE RESTRICT,
    visited_operator_id BIGINT NOT NULL REFERENCES operators(operator_id) ON DELETE RESTRICT,
    session_start TIMESTAMP NOT NULL,
    session_end TIMESTAMP,
    service_type VARCHAR(20) NOT NULL CHECK (service_type IN ('voice', 'sms', 'data_3g', 'data_4g', 'data_5g')),
    duration_sec INT DEFAULT 0 CHECK (duration_sec >= 0),
    data_volume_mb DECIMAL(10,3) DEFAULT 0.000 CHECK (data_volume_mb >= 0),
    direction VARCHAR(20) NOT NULL CHECK (direction IN ('outbound', 'inbound', 'local', 'home')),
    cdr_status VARCHAR(20) NOT NULL DEFAULT 'completed' CHECK (cdr_status IN ('completed', 'partial', 'failed')),
    
    CONSTRAINT chk_session_end CHECK (session_end IS NULL OR session_end >= session_start)
);
COMMENT ON TABLE roaming_sessions IS 'Детализированные записи (CDR) о сессиях абонентов в роуминге';

CREATE TABLE billing_settlements (
    settlement_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    agreement_id BIGINT NOT NULL REFERENCES roaming_agreements(agreement_id) ON DELETE RESTRICT,
    period_start DATE NOT NULL,
    period_end DATE NOT NULL,
    total_minutes DECIMAL(10,2) DEFAULT 0,
    total_data_mb DECIMAL(12,3) DEFAULT 0,
    total_sms INT DEFAULT 0,
    amount_due DECIMAL(12,2) DEFAULT 0,
    currency CHAR(3) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'disputed')),
    
    CONSTRAINT chk_settlement_dates CHECK (period_end >= period_start)
);
COMMENT ON TABLE billing_settlements IS 'Периодические акты взаиморасчётов между операторами';

CREATE TABLE roaming_alerts (
    alert_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscriber_id BIGINT NOT NULL REFERENCES subscribers(subscriber_id) ON DELETE RESTRICT,
    visited_operator_id BIGINT NOT NULL REFERENCES operators(operator_id) ON DELETE RESTRICT,
    alert_type VARCHAR(30) NOT NULL CHECK (alert_type IN ('high_data_usage', 'unusual_dest', 'sim_swap', 'imsi_catch', 'threshold_exceeded')),
    severity VARCHAR(10) NOT NULL CHECK (severity IN ('low', 'medium', 'high', 'critical')),
    threshold_value DECIMAL(10,3),
    actual_value DECIMAL(10,3) NOT NULL,
    triggered_at TIMESTAMP NOT NULL DEFAULT NOW(),
    action_taken VARCHAR(50) CHECK (action_taken IN ('none', 'notify', 'throttle', 'block', 'suspend')),
    resolved_by VARCHAR(100),
    resolved_at TIMESTAMP
);

COMMENT ON TABLE roaming_alerts IS 'Оповещения системы мониторинга аномального поведения в роуминге';

CREATE INDEX idx_subscribers_home_op ON subscribers(home_operator_id);
CREATE INDEX idx_sessions_subscriber ON roaming_sessions(subscriber_id);
CREATE INDEX idx_sessions_visited_op ON roaming_sessions(visited_operator_id);
CREATE INDEX idx_sessions_start ON roaming_sessions(session_start);
CREATE INDEX idx_sessions_cdr_status ON roaming_sessions(cdr_status);
CREATE INDEX idx_tariffs_agreement ON tariff_rates(agreement_id);
CREATE INDEX idx_settlements_agreementON ON billing_settlements(agreement_id);
CREATE INDEX idx_settlements_period ON billing_settlements(period_start, period_end);

COMMIT;