import { describe, it, expect, beforeEach } from 'vitest';
import { Clarinet, Tx, Chain, Account, types } from '@hirosystems/clarinet-js';

const contractName = 'rt-payment-tracking';

describe('Real-Time Payment Tracking Dashboard', () => {
  let chain;
  let accounts;
  let deployer, user1, user2;

  beforeEach(() => {
    const clarinet = new Clarinet();
    chain = clarinet.createEmptyChain();
    accounts = clarinet.getAccounts();
    
    deployer = accounts.get('deployer');
    user1 = accounts.get('wallet_1');
    user2 = accounts.get('wallet_2');
  });

  describe('Payment Creation', () => {
    it('should create a new payment successfully', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(1000),
            types.ascii('transfer'),
            types.ascii('Test payment'),
            types.ascii('REF-001')
          ],
          user1.address
        ),
      ]);

      expect(block.receipts).toHaveLength(1);
      expect(block.receipts[0].result).toContain('(ok u1)');
    });

    it('should reject payment with zero amount', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(0),
            types.ascii('transfer'),
            types.ascii('Invalid payment'),
            types.ascii('REF-002')
          ],
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(err u102)'); // ERR_INVALID_AMOUNT
    });

    it('should increment payment counter after creation', () => {
      // Create first payment
      chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(500),
            types.ascii('payment'),
            types.ascii('First payment'),
            types.ascii('REF-003')
          ],
          user1.address
        ),
      ]);

      // Create second payment
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(750),
            types.ascii('payment'),
            types.ascii('Second payment'),
            types.ascii('REF-004')
          ],
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(ok u2)');
    });
  });

  describe('Payment Status Updates', () => {
    beforeEach(() => {
      // Create a payment for testing
      chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(1000),
            types.ascii('transfer'),
            types.ascii('Test payment for status update'),
            types.ascii('REF-STATUS-001')
          ],
          user1.address
        ),
      ]);
    });

    it('should update payment status successfully', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'update-payment-status',
          [
            types.uint(1),
            types.uint(2), // STATUS_PROCESSING
            types.ascii('Payment is being processed')
          ],
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(ok true)');
    });

    it('should reject invalid status codes', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'update-payment-status',
          [
            types.uint(1),
            types.uint(10), // Invalid status
            types.ascii('Invalid status update')
          ],
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(err u104)'); // ERR_INVALID_STATUS
    });

    it('should reject unauthorized status updates', () => {
      // Try to update from unauthorized account
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'update-payment-status',
          [
            types.uint(1),
            types.uint(3), // STATUS_COMPLETED
            types.ascii('Unauthorized update attempt')
          ],
          accounts.get('wallet_3').address // Unauthorized user
        ),
      ]);

      expect(block.receipts[0].result).toContain('(err u100)'); // ERR_UNAUTHORIZED
    });
  });

  describe('Payment Processing', () => {
    beforeEach(() => {
      // Create a payment for processing
      chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(2000),
            types.ascii('process-test'),
            types.ascii('Payment for processing test'),
            types.ascii('REF-PROCESS-001')
          ],
          user1.address
        ),
      ]);
    });

    it('should process payment successfully', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'process-payment',
          [types.uint(1)],
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(ok true)');
    });

    it('should reject processing non-existent payment', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          contractName,
          'process-payment',
          [types.uint(999)], // Non-existent payment ID
          user1.address
        ),
      ]);

      expect(block.receipts[0].result).toContain('(err u101)'); // ERR_PAYMENT_NOT_FOUND
    });
  });

  describe('Read-Only Functions', () => {
    beforeEach(() => {
      // Setup test data
      chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(1500),
            types.ascii('readonly-test'),
            types.ascii('Payment for readonly tests'),
            types.ascii('REF-READONLY-001')
          ],
          user1.address
        ),
      ]);
    });

    it('should retrieve payment details', () => {
      const result = chain.callReadOnlyFn(
        contractName,
        'get-payment',
        [types.uint(1)],
        user1.address
      );

      expect(result.result).toContain('(ok (some');
      expect(result.result).toContain('amount: u1500');
    });

    it('should return dashboard summary', () => {
      const result = chain.callReadOnlyFn(
        contractName,
        'get-dashboard-summary',
        [],
        user1.address
      );

      expect(result.result).toContain('total-payments: u1');
      expect(result.result).toContain('total-volume: u1500');
    });

    it('should get real-time stats', () => {
      const result = chain.callReadOnlyFn(
        contractName,
        'get-realtime-stats',
        [],
        user1.address
      );

      expect(result.result).toContain('total-payments: u1');
      expect(result.result).toContain('system-health: "OPERATIONAL"');
    });

    it('should retrieve user analytics', () => {
      const result = chain.callReadOnlyFn(
        contractName,
        'get-user-analytics',
        [types.principal(user1.address)],
        user1.address
      );

      expect(result.result).toContain('(ok (some');
      expect(result.result).toContain('total-sent:');
    });

    it('should return none for non-existent payment', () => {
      const result = chain.callReadOnlyFn(
        contractName,
        'get-payment',
        [types.uint(999)],
        user1.address
      );

      expect(result.result).toContain('(ok none)');
    });
  });

  describe('Dashboard Integration', () => {
    it('should handle multiple payments and track totals', () => {
      // Create multiple payments
      const payments = [
        [user2.address, 1000, 'payment1'],
        [user2.address, 2000, 'payment2'],
        [user1.address, 500, 'payment3']
      ];

      const blocks = payments.map((payment, index) => 
        chain.mineBlock([
          Tx.contractCall(
            contractName,
            'create-payment',
            [
              types.principal(payment[0]),
              types.uint(payment[1]),
              types.ascii('multi-test'),
              types.ascii(`Multi payment ${index + 1}`),
              types.ascii(`REF-MULTI-${index + 1}`)
            ],
            user1.address
          ),
        ])
      );

      // Verify all payments were created
      blocks.forEach((block, index) => {
        expect(block.receipts[0].result).toContain(`(ok u${index + 1})`);
      });

      // Check dashboard summary
      const summary = chain.callReadOnlyFn(
        contractName,
        'get-dashboard-summary',
        [],
        user1.address
      );

      expect(summary.result).toContain('total-payments: u3');
      expect(summary.result).toContain('total-volume: u3500');
    });

    it('should track payments by status', () => {
      // Create payment
      chain.mineBlock([
        Tx.contractCall(
          contractName,
          'create-payment',
          [
            types.principal(user2.address),
            types.uint(1000),
            types.ascii('status-test'),
            types.ascii('Status tracking test'),
            types.ascii('REF-STATUS-TRACK-001')
          ],
          user1.address
        ),
      ]);

      // Test status lookup
      const statusResult = chain.callReadOnlyFn(
        contractName,
        'get-payments-by-status',
        [types.uint(1)], // STATUS_PENDING
        user1.address
      );

      expect(statusResult.result).toContain('status: u1');
      expect(statusResult.result).toContain('description: "Pending"');
    });
  });
});