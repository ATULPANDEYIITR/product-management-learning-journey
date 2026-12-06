'use strict';

/**
 * Growth Loop Event Engine
 *
 * Implements event-driven growth attribution, conversion funnels,
 * referral tracking, content distribution, paid acquisition,
 * product activation, and growth policy evaluation.
 *
 * Runtime: Node.js 18+
 */

const { EventEmitter } = require('node:events');
const fs = require('node:fs/promises');
const crypto = require('node:crypto');

const LOOP_TYPES = Object.freeze({
    VIRAL: 'viral',
    CONTENT: 'content',
    PAID: 'paid',
    REFERRAL: 'referral',
    PRODUCT_LED: 'product_led'
});

const EVENT_TYPES = Object.freeze({
    VISIT: 'visit',
    SIGNUP: 'signup',
    ACTIVATION: 'activation',
    INVITATION: 'invitation',
    REFERRAL: 'referral',
    PURCHASE: 'purchase',
    CONTENT_PUBLISHED: 'content_published',
    AD_CLICK: 'ad_click'
});

class GrowthError extends Error {}
class ValidationError extends GrowthError {}
class AttributionError extends GrowthError {}

function requireNonNegative(value, name) {
    if (!Number.isFinite(value) || value < 0) {
        throw new ValidationError(`${name} must be a non-negative number.`);
    }
}

function requireRate(value, name) {
    if (!Number.isFinite(value) || value < 0 || value > 1) {
        throw new ValidationError(`${name} must be between 0 and 1.`);
    }
}

function safeIdentifier(value, name) {
    if (typeof value !== 'string' || !value.trim() || value.length > 120) {
        throw new ValidationError(`Invalid ${name}.`);
    }
    return value.trim();
}

class GrowthEvent {
    constructor({
        id = crypto.randomUUID(),
        type,
        userId,
        loopType,
        timestamp = Date.now(),
        metadata = {}
    }) {
        if (!Object.values(EVENT_TYPES).includes(type)) {
            throw new ValidationError('Unsupported event type.');
        }

        if (!Object.values(LOOP_TYPES).includes(loopType)) {
            throw new ValidationError('Unsupported loop type.');
        }

        this.id = safeIdentifier(id, 'event ID');
        this.type = type;
        this.userId = safeIdentifier(userId, 'user ID');
        this.loopType = loopType;

        requireNonNegative(timestamp, 'timestamp');

        if (
            metadata === null ||
            typeof metadata !== 'object' ||
            Array.isArray(metadata)
        ) {
            throw new ValidationError('Metadata must be an object.');
        }

        this.timestamp = timestamp;
        this.metadata = Object.freeze({ ...metadata });
        Object.freeze(this);
    }
}

class GrowthLoop {
    constructor({
        id,
        type,
        conversionRate,
        invitationsPerConversion,
        retentionRate,
        costPerVisitor = 0,
        revenuePerConversion = 0
    }) {
        this.id = safeIdentifier(id, 'loop ID');

        if (!Object.values(LOOP_TYPES).includes(type)) {
            throw new ValidationError('Unknown growth-loop type.');
        }

        requireRate(conversionRate, 'conversionRate');
        requireRate(retentionRate, 'retentionRate');

        requireNonNegative(
            invitationsPerConversion,
            'invitationsPerConversion'
        );

        requireNonNegative(costPerVisitor, 'costPerVisitor');
        requireNonNegative(revenuePerConversion, 'revenuePerConversion');

        this.type = type;
        this.conversionRate = conversionRate;
        this.invitationsPerConversion = invitationsPerConversion;
        this.retentionRate = retentionRate;
        this.costPerVisitor = costPerVisitor;
        this.revenuePerConversion = revenuePerConversion;
        this.enabled = true;
        this.events = 0;
    }

    get coefficient() {
        return this.conversionRate * this.invitationsPerConversion;
    }

    evaluate() {
        return Object.freeze({
            id: this.id,
            type: this.type,
            coefficient: this.coefficient,
            selfSustaining: this.coefficient > 1,
            retentionRate: this.retentionRate,
            enabled: this.enabled
        });
    }
}

class GrowthPolicy {
    constructor({
        minimumRetention = 0.2,
        maximumAcquisitionCost = 100,
        requirePositiveMargin = true
    } = {}) {
        requireRate(minimumRetention, 'minimumRetention');
        requireNonNegative(maximumAcquisitionCost, 'maximumAcquisitionCost');

        this.minimumRetention = minimumRetention;
        this.maximumAcquisitionCost = maximumAcquisitionCost;
        this.requirePositiveMargin = requirePositiveMargin;
    }

    evaluate(loop) {
        const reasons = [];

        if (loop.retentionRate < this.minimumRetention) {
            reasons.push('Retention below policy threshold');
        }

        if (loop.costPerVisitor > this.maximumAcquisitionCost) {
            reasons.push('Acquisition cost exceeds policy threshold');
        }

        if (
            this.requirePositiveMargin &&
            loop.revenuePerConversion * loop.conversionRate <
            loop.costPerVisitor
        ) {
            reasons.push('Expected revenue does not cover acquisition cost');
        }

        return Object.freeze({
            approved: reasons.length === 0,
            reasons
        });
    }
}

class GrowthEngine extends EventEmitter {
    #loops = new Map();
    #events = new Map();
    #users = new Set();
    #referrals = new Map();
    #attribution = new Map();

    constructor(policy = new GrowthPolicy()) {
        super();
        this.policy = policy;
    }

    registerLoop(loop) {
        if (!(loop instanceof GrowthLoop)) {
            throw new ValidationError('A GrowthLoop instance is required.');
        }

        if (this.#loops.has(loop.id)) {
            throw new ValidationError('Duplicate loop identifier.');
        }

        this.#loops.set(loop.id, loop);
        this.emit('loop:registered', loop.evaluate());
    }

    getLoop(id) {
        const loop = this.#loops.get(id);
        if (!loop) {
            throw new ValidationError(`Unknown loop: ${id}`);
        }
        return loop;
    }

    track(input) {
        const event = input instanceof GrowthEvent
            ? input
            : new GrowthEvent(input);

        // Idempotency prevents duplicate event ingestion.
        if (this.#events.has(event.id)) {
            return Object.freeze({
                accepted: false,
                reason: 'duplicate_event',
                eventId: event.id
            });
        }

        const loop = [...this.#loops.values()].find(
            candidate => candidate.type === event.loopType
        );

        if (!loop || !loop.enabled) {
            throw new ValidationError('Growth loop is unavailable.');
        }

        const decision = this.policy.evaluate(loop);

        if (!decision.approved) {
            this.emit('policy:rejected', {
                loopId: loop.id,
                reasons: decision.reasons
            });
        }

        this.#events.set(event.id, event);
        loop.events++;

        if (event.type === EVENT_TYPES.SIGNUP) {
            this.#users.add(event.userId);
            this.#attribution.set(event.userId, event.loopType);
        }

        if (event.type === EVENT_TYPES.INVITATION) {
            const referralCode = event.metadata.referralCode;

            if (typeof referralCode !== 'string' || !referralCode.trim()) {
                throw new AttributionError('Referral code is required.');
            }

            const inviter = event.userId;

            this.#referrals.set(referralCode, {
                inviter,
                createdAt: event.timestamp,
                conversions: 0
            });
        }

        if (event.type === EVENT_TYPES.REFERRAL) {
            const code = event.metadata.referralCode;
            const referral = this.#referrals.get(code);

            if (!referral) {
                throw new AttributionError('Unknown referral code.');
            }

            if (referral.inviter === event.userId) {
                throw new AttributionError('Self-referrals are prohibited.');
            }

            referral.conversions++;
            this.#attribution.set(event.userId, LOOP_TYPES.REFERRAL);
        }

        this.emit('event:tracked', {
            eventId: event.id,
            type: event.type,
            loopType: event.loopType
        });

        return Object.freeze({
            accepted: true,
            eventId: event.id,
            policyApproved: decision.approved
        });
    }

    report() {
        const byType = new Map();

        for (const event of this.#events.values()) {
            const current = byType.get(event.loopType) || {
                events: 0,
                signups: 0,
                activations: 0,
                purchases: 0
            };

            current.events++;

            if (event.type === EVENT_TYPES.SIGNUP) current.signups++;
            if (event.type === EVENT_TYPES.ACTIVATION) current.activations++;
            if (event.type === EVENT_TYPES.PURCHASE) current.purchases++;

            byType.set(event.loopType, current);
        }

        return Object.freeze({
            uniqueUsers: this.#users.size,
            totalEvents: this.#events.size,
            referralCodes: this.#referrals.size,
            loops: [...this.#loops.values()].map(loop => ({
                ...loop.evaluate(),
                eventMetrics: byType.get(loop.type) || {
                    events: 0,
                    signups: 0,
                    activations: 0,
                    purchases: 0
                }
            }))
        });
    }

    async export(filename) {
        const destination = require('node:path').resolve(filename);

        if (!destination.endsWith('.json')) {
            throw new ValidationError('Export filename must end in .json.');
        }

        const temporary = `${destination}.${crypto.randomUUID()}.tmp`;

        try {
            await fs.writeFile(
                temporary,
                JSON.stringify(this.report(), null, 2),
                { encoding: 'utf8', flag: 'wx', mode: 0o600 }
            );

            await fs.rename(temporary, destination);
        } catch (error) {
            await fs.unlink(temporary).catch(() => {});
            throw error;
        }
    }
}

async function main() {
    const engine = new GrowthEngine(
        new GrowthPolicy({
            minimumRetention: 0.30,
            maximumAcquisitionCost: 50
        })
    );

    engine.on('event:tracked', event => {
        console.log('TRACKED:', event.type, event.eventId);
    });

    engine.on('policy:rejected', event => {
        console.error('POLICY WARNING:', event.reasons);
    });

    engine.registerLoop(new GrowthLoop({
        id: 'viral-sharing',
        type: LOOP_TYPES.VIRAL,
        conversionRate: 0.12,
        invitationsPerConversion: 1.8,
        retentionRate: 0.70
    }));

    engine.registerLoop(new GrowthLoop({
        id: 'content-distribution',
        type: LOOP_TYPES.CONTENT,
        conversionRate: 0.08,
        invitationsPerConversion: 1.4,
        retentionRate: 0.75,
        revenuePerConversion: 25
    }));

    engine.registerLoop(new GrowthLoop({
        id: 'paid-acquisition',
        type: LOOP_TYPES.PAID,
        conversionRate: 0.10,
        invitationsPerConversion: 1,
        retentionRate: 0.80,
        costPerVisitor: 2.5,
        revenuePerConversion: 40
    }));

    engine.registerLoop(new GrowthLoop({
        id: 'customer-referrals',
        type: LOOP_TYPES.REFERRAL,
        conversionRate: 0.25,
        invitationsPerConversion: 1.5,
        retentionRate: 0.85,
        costPerVisitor: 0.5,
        revenuePerConversion: 30
    }));

    engine.registerLoop(new GrowthLoop({
        id: 'product-invitations',
        type: LOOP_TYPES.PRODUCT_LED,
        conversionRate: 0.15,
        invitationsPerConversion: 2,
        retentionRate: 0.80,
        costPerVisitor: 0.2,
        revenuePerConversion: 35
    }));

    const now = Date.now();

    engine.track({
        type: EVENT_TYPES.SIGNUP,
        userId: 'user-100',
        loopType: LOOP_TYPES.VIRAL,
        timestamp: now
    });

    engine.track({
        type: EVENT_TYPES.ACTIVATION,
        userId: 'user-100',
        loopType: LOOP_TYPES.PRODUCT_LED,
        timestamp: now + 1000
    });

    engine.track({
        type: EVENT_TYPES.INVITATION,
        userId: 'user-100',
        loopType: LOOP_TYPES.PRODUCT_LED,
        timestamp: now + 2000,
        metadata: { referralCode: 'REF-100' }
    });

    engine.track({
        type: EVENT_TYPES.REFERRAL,
        userId: 'user-200',
        loopType: LOOP_TYPES.REFERRAL,
        timestamp: now + 3000,
        metadata: { referralCode: 'REF-100' }
    });

    console.log('\nGROWTH REPORT');
    console.log(JSON.stringify(engine.report(), null, 2));

    await engine.export('./growth-report.json');
    console.log('\nReport exported successfully.');
}

main().catch(error => {
    console.error('Growth engine failed:', error.message);
    process.exitCode = 1;
});
